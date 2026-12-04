"""AutoIt3 source parsing helpers shared by the offline checks.

Deliberately dependency-free and deterministic: no network, no AutoIt, no
third-party packages. Only enough parsing to resolve includes, functions,
declarations and comment/string boundaries.
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

FUNC_RE = re.compile(r"^\s*Func\s+([A-Za-z_]\w*)\s*\((.*?)\)", re.IGNORECASE)
CALL_RE = re.compile(r"\b([A-Za-z_]\w*)\s*\(")
VAR_RE = re.compile(r"\$([A-Za-z_]\w*)")
INCLUDE_RE = re.compile(r'^\s*#include\s+"([^"]+)"', re.IGNORECASE)
ONCE_RE = re.compile(r"^\s*#include-once", re.IGNORECASE | re.MULTILINE)


@dataclass
class Issue:
    level: str          # ERROR | WARN
    code: str
    path: str
    line: int
    message: str

    def render(self) -> str:
        loc = f"{self.path}:{self.line}" if self.line else self.path
        return f"[{self.level}] {self.code} {loc}: {self.message}"


@dataclass
class Au3File:
    path: Path
    rel: str
    raw: bytes
    text: str
    lines: list[str]
    code: list[str] = field(default_factory=list)

    @property
    def has_bom(self) -> bool:
        return self.raw.startswith(b"\xef\xbb\xbf")

    @property
    def non_ascii(self) -> int:
        return sum(1 for byte in self.raw if byte > 127)


def strip_code(text: str) -> list[str]:
    """Remove comments and string literals, keep line numbering intact."""
    out: list[str] = []
    in_block_comment = False
    for line in text.splitlines():
        result = []
        i = 0
        in_str = None
        while i < len(line):
            ch = line[i]
            if in_block_comment:
                if line[i:i + 3].lower() == "#ce":
                    in_block_comment = False
                    i += 3
                    continue
                i += 1
                continue
            if in_str:
                if ch == in_str:
                    if i + 1 < len(line) and line[i + 1] == in_str:
                        i += 2
                        continue
                    in_str = None
                i += 1
                continue
            if ch == ";":
                break
            if ch in "\"'":
                in_str = ch
                result.append(" ")
                i += 1
                continue
            if ch == "#" and line[i:i + 3].lower() == "#cs":
                in_block_comment = True
                i += 3
                continue
            result.append(ch)
            i += 1
        out.append("".join(result))
    return out


def load_files() -> tuple[list[Au3File], list[Issue], dict[str, Au3File]]:
    files: list[Au3File] = []
    issues: list[Issue] = []
    by_rel: dict[str, Au3File] = {}
    for path in sorted(ROOT.rglob("*.au3")):
        if any(part in {".git", "__pycache__"} for part in path.parts):
            continue
        raw = path.read_bytes()
        rel = path.relative_to(ROOT).as_posix()
        try:
            text = raw.decode("utf-8-sig")
        except UnicodeDecodeError as exc:
            issues.append(Issue("ERROR", "ENC001", rel, 0,
                                f"file is not valid UTF-8: {exc}"))
            text = raw.decode("latin-1")
        au3 = Au3File(path=path, rel=rel, raw=raw, text=text,
                      lines=text.splitlines())
        au3.code = strip_code(text)
        files.append(au3)
        by_rel[rel] = au3
    return files, issues, by_rel


def relative_includes(au3: Au3File) -> list[tuple[str, int]]:
    """Resolve relative #include targets against the raw lines.

    Must not use the comment-stripped lines: the quoted path is a string
    literal and would be removed by strip_code().
    """
    result = []
    for lineno, line in enumerate(au3.lines, start=1):
        match = INCLUDE_RE.match(line)
        if not match:
            continue
        target = au3.path.parent / match.group(1).replace("\\", "/")
        try:
            result.append((target.resolve().relative_to(ROOT).as_posix(), lineno))
        except ValueError:
            result.append((f"<outside>/{match.group(1)}", lineno))
    return result


def function_spans(au3: Au3File) -> list[tuple[str, int, int, list[str]]]:
    """Return [(name, start_line, end_line, params)] for each function."""
    result = []
    current = None
    for lineno, line in enumerate(au3.code, start=1):
        match = FUNC_RE.match(line)
        if match:
            params = [p.strip() for p in match.group(2).split(",") if p.strip()]
            current = (match.group(1), lineno, lineno, params)
            continue
        if current and re.match(r"^\s*EndFunc\b", line, re.IGNORECASE):
            result.append((current[0], current[1], lineno, current[3]))
            current = None
    if current:
        result.append((current[0], current[1], len(au3.code), current[3]))
    return result


def build_programs(files: list[Au3File], by_rel: dict[str, Au3File]
                   ) -> dict[str, list[str]]:
    """Return {entry_file: sorted list of files in its include closure}."""
    included_by_others: set[str] = set()
    for au3 in files:
        for target, _line in relative_includes(au3):
            included_by_others.add(target)

    programs: dict[str, list[str]] = {}
    for au3 in files:
        entry = au3.rel
        if entry in included_by_others:
            continue
        closure: list[str] = []
        pending = [entry]
        seen: set[str] = set()
        while pending:
            current = pending.pop()
            if current in seen or current not in by_rel:
                continue
            seen.add(current)
            closure.append(current)
            for target, _line in relative_includes(by_rel[current]):
                if target not in seen:
                    pending.append(target)
        programs[entry] = sorted(closure)
    return programs


def program_declarations(closure: list[str], by_rel: dict[str, Au3File]
                         ) -> tuple[set[str], set[str]]:
    """Return (all declared names, global names) for a program."""
    everything: set[str] = set()
    globals_set: set[str] = set()
    for rel in closure:
        au3 = by_rel[rel]
        for line in au3.code:
            is_global = re.match(r"^\s*Global\b", line, re.IGNORECASE) is not None
            if re.search(r"\b(?:Local|Global|Dim|Static)\b", line, re.IGNORECASE):
                for var in VAR_RE.findall(line):
                    everything.add(var)
                    if is_global or var.startswith("g_"):
                        globals_set.add(var)
    return everything, globals_set
