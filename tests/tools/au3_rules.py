#!/usr/bin/env python3
"""Rule set of the offline AutoIt static analyzer.

Every check is a pure function over the parsed sources in au3_parser.py.
The CLI entry point lives in au3_static_analyzer.py.
"""

from __future__ import annotations

import re

from au3_parser import (
    ONCE_RE, ROOT,
    Au3File, Issue,
    function_spans, relative_includes,
)

GDI_TYPES = ("Brush", "Pen", "Font", "StringFormat", "Path", "FontFamily",
             "Graphics", "Bitmap", "Image", "Region")

BLOCK_PAIRS = {
    "if": "endif", "while": "wend", "for": "next", "switch": "endswitch",
    "with": "endwith", "select": "endselect", "func": "endfunc", "do": "until",
}

SECRET_PATTERNS = [
    # Built from pieces: the patterns that find a user profile path must
    # not put one literally into this file (hygiene scans flag that).
    (re.compile(r"C:" + r"\\\\" + r"Users" + r"\\\\" + r"[A-Za-z0-9_.-]+",
                re.IGNORECASE), "local user path"),
    (re.compile(r"/c/" + r"Users/" + r"[A-Za-z0-9_.-]+", re.IGNORECASE),
     "local user path"),
    (re.compile(r"/home/[A-Za-z0-9_.-]+/", re.IGNORECASE), "local user path"),
    (re.compile(r"\bghp_[A-Za-z0-9]{20,}"), "GitHub token"),
    (re.compile(r"\bsk-[A-Za-z0-9]{20,}"), "API key"),
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"), "private key"),
    (re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b"),
     "email address"),
    (re.compile(r"\b(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}\b"),
     "IP address"),
]

FORBIDDEN_SUFFIXES = {".exe", ".a3x", ".tmp", ".temp", ".bak", ".backup", ".log"}


def check_encoding(files: list[Au3File]) -> list[Issue]:
    issues = []
    for au3 in files:
        if au3.non_ascii and not au3.has_bom:
            issues.append(Issue(
                "ERROR", "ENC002", au3.rel, 1,
                f"{au3.non_ascii} non-ASCII bytes but no UTF-8 BOM "
                "(AutoIt would decode the file as ANSI)"))
    return issues


def check_includes(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    issues = []
    included: set[str] = set()

    # Two passes: the "is included by someone" test must not depend on order
    for au3 in files:
        for target, lineno in relative_includes(au3):
            included.add(target)
            if target not in by_rel:
                issues.append(Issue(
                    "ERROR", "INC001", au3.rel, lineno,
                    f"include target does not exist: {target}"))

    for au3 in files:
        if au3.rel in included and ONCE_RE.search(au3.text) is None:
            issues.append(Issue(
                "ERROR", "INC002", au3.rel, 1,
                "module is included by another file but lacks #include-once"))
    return issues


def check_duplicate_includes(files: list[Au3File]) -> list[Issue]:
    """A file must not include the same module twice.

    #include-once makes a repeat harmless at runtime, so this never breaks
    the build - but a duplicated include block is a merge artifact and it
    hides a genuinely repeated include behind a harmless-looking line.
    """
    issues = []
    for au3 in files:
        first_seen: dict[str, int] = {}
        for target, lineno in relative_includes(au3):
            if target in first_seen:
                issues.append(Issue(
                    "ERROR", "INC003", au3.rel, lineno,
                    f"duplicate include of {target} "
                    f"(first included on line {first_seen[target]})"))
            else:
                first_seen[target] = lineno
    return issues


def statement_on(code: list[str], index: int) -> str:
    """The statement that starts on line `index`, in lower case.

    A line ending in " _" continues on the next one, as in AutoIt.
    """
    parts = [code[index].strip().lower()]
    while parts[-1].endswith(" _") and index + 1 < len(code):
        index += 1
        parts.append(code[index].strip().lower())
    return " ".join(parts)


def check_blocks(au3: Au3File) -> list[Issue]:
    issues = []
    stack: list[tuple[str, int]] = []
    closers = {end: start for start, end in BLOCK_PAIRS.items()}

    for lineno, line in enumerate(au3.code, start=1):
        stripped = line.strip()
        if not stripped:
            continue
        low = stripped.lower()

        if low.startswith("#region"):
            stack.append(("#region", lineno))
            continue
        if low.startswith("#endregion"):
            if stack and stack[-1][0] == "#region":
                stack.pop()
            else:
                issues.append(Issue("ERROR", "BLK001", au3.rel, lineno,
                                    "#EndRegion without matching #Region"))
            continue

        head = low.split("(", 1)[0]

        if head.startswith("if ") or head == "if":
            # A one-line If may break its condition over lines: its Then
            # stands on one of them, not on the first
            if re.search(r"\bthen\s+\S", statement_on(au3.code, lineno - 1)):
                continue
            stack.append(("if", lineno))
            continue
        if head.startswith("elseif") or low.startswith("else"):
            continue
        if head.startswith("while"):
            stack.append(("while", lineno))
            continue
        if head.startswith("for "):
            stack.append(("for", lineno))
            continue
        if head.startswith("switch"):
            stack.append(("switch", lineno))
            continue
        if head.startswith("select"):
            stack.append(("select", lineno))
            continue
        if head.startswith("with"):
            stack.append(("with", lineno))
            continue
        if head.startswith("func "):
            stack.append(("func", lineno))
            continue
        if head == "do":
            stack.append(("do", lineno))
            continue

        keyword = head.split(" ", 1)[0]
        if keyword in closers:
            start = closers[keyword]
            while stack and stack[-1][0] != start:
                open_name, open_line = stack.pop()
                issues.append(Issue(
                    "ERROR", "BLK002", au3.rel, open_line,
                    f"'{open_name}' block is not closed before "
                    f"'{keyword}' on line {lineno}"))
            if not stack:
                issues.append(Issue("ERROR", "BLK003", au3.rel, lineno,
                                    f"'{keyword}' without matching '{start}'"))
            else:
                stack.pop()

    for open_name, open_line in stack:
        issues.append(Issue("ERROR", "BLK004", au3.rel, open_line,
                            f"'{open_name}' block is never closed"))
    return issues


def check_short_circuit(files: list[Au3File]) -> list[Issue]:
    """AutoIt evaluates both sides of And/Or - array indexing must be guarded
    by a separate IsArray()/error check, never combined in one condition."""
    issues = []
    array_pattern = re.compile(
        r"IsArray\(\$(\w+)\)\s+(?:Or|And)\s+\$\1\s*\[", re.IGNORECASE)
    # A DllCall result is indexed in the same condition that checks @error.
    # If the call failed, AutoIt returns a scalar and the subscript aborts.
    error_pattern = re.compile(
        r"(?:Not\s+)?@error\s+(?:Or|And)\s+(?:Not\s+)?\$\w+\s*\[",
        re.IGNORECASE)
    for au3 in files:
        for lineno, line in enumerate(au3.code, start=1):
            if array_pattern.search(line):
                issues.append(Issue(
                    "ERROR", "SC001", au3.rel, lineno,
                    "AutoIt does not short-circuit And/Or - index the array "
                    "only after a separate IsArray() check"))
            elif error_pattern.search(line):
                issues.append(Issue(
                    "WARN", "SC001", au3.rel, lineno,
                    "AutoIt does not short-circuit And/Or - the array is "
                    "indexed in the same condition that checks @error"))
    return issues


def check_dllcall_byref(files: list[Au3File]) -> list[Issue]:
    """Scalar by-reference DllCall parameters must be literals.

    AutoIt never writes an out-parameter back into the variable that was
    passed in - the value is only in the returned array. A variable suggests
    a write-back that does not happen, so the caller silently reads the
    initial value. A DllStruct is not affected: it is a buffer and is filled
    in place.
    """
    issues = []
    byref_variable = re.compile(
        r'"(?:int|uint|dword|long|short|byte|bool|float|double|char|wchar|'
        r'ptr|hwnd|handle)\*"\s*,\s*\$', re.IGNORECASE)
    for au3 in files:
        # The type names are string literals, so the raw lines are needed here.
        for lineno, line in enumerate(au3.lines, start=1):
            if "DllCall(" not in line:
                continue
            for match in byref_variable.finditer(line):
                issues.append(Issue(
                    "ERROR", "DLL001", au3.rel, lineno,
                    f"by-reference DllCall parameter {match.group(0)} is a "
                    "variable - AutoIt does not write it back; pass a literal "
                    "and read the result array"))
    return issues


def check_gdi_balance(files: list[Au3File]) -> list[Issue]:
    """Every GDI+ object created into a *local* must be disposed in the same
    function. Objects stored in a global ($g_...) are long-lived and are
    released by the module's shutdown function instead."""
    issues = []
    create_re = re.compile(r"_GDIPlus_(\w*?)Create\w*\s*\(", re.IGNORECASE)
    dispose_re = re.compile(r"_GDIPlus_(\w*?)Dispose\s*\(", re.IGNORECASE)
    global_assign_re = re.compile(r"\$g_\w+\s*=\s*_GDIPlus_\w*Create",
                                  re.IGNORECASE)

    for au3 in files:
        for name, start, end, _params in function_spans(au3):
            created: dict[str, int] = {}
            disposed: dict[str, int] = {}
            for line in au3.code[start - 1:end]:
                local_line = global_assign_re.sub(" ", line)
                for match in create_re.finditer(local_line):
                    kind = match.group(1) or "Graphics"
                    created[kind] = created.get(kind, 0) + 1
                for match in dispose_re.finditer(line):
                    kind = match.group(1) or "Graphics"
                    disposed[kind] = disposed.get(kind, 0) + 1

            for kind, count in created.items():
                if kind not in GDI_TYPES:
                    continue
                if disposed.get(kind, 0) < count:
                    issues.append(Issue(
                        "ERROR", "GDI001", au3.rel, start,
                        f"{name}() creates {count}x GDI+ {kind} but disposes "
                        f"{disposed.get(kind, 0)}x"))
    return issues


def check_devinfo(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    issues: list[Issue] = []
    target = "src/modules/MonitorDetection.au3"
    au3 = by_rel.get(target)
    if not au3:
        return issues

    match = re.search(r"Func\s+_DevModeStruct\s*\(\s*\)(.*?)EndFunc", au3.text,
                      re.DOTALL | re.IGNORECASE)
    if not match:
        issues.append(Issue("ERROR", "MON000", target, 1,
                            "_DevModeStruct() helper is missing"))
        return issues

    body = match.group(1)
    line = au3.text[:match.start()].count("\n") + 1

    if re.search(r"\bdword\s+dmPositionX\b", body, re.IGNORECASE):
        issues.append(Issue("ERROR", "MON001", target, line,
                            "dmPosition must not be an unsigned dword - monitors "
                            "left of/above the primary have negative coordinates"))
    if not re.search(r"\blong\s+dmPositionX\b", body, re.IGNORECASE):
        issues.append(Issue("ERROR", "MON002", target, line,
                            "dmPositionX must be declared as signed long"))

    pos_decl = body.lower().find("dmpositionx")
    pels_decl = body.lower().find("dmpelswidth")
    if pos_decl == -1 or pels_decl == -1 or pos_decl > pels_decl:
        issues.append(Issue("ERROR", "MON003", target, line,
                            "dmPositionX must be declared before dmPelsWidth "
                            "(offset 76), not appended at the struct end"))

    if len(re.findall(r"Func\s+_DevModeStruct", au3.text, re.IGNORECASE)) != 1:
        issues.append(Issue("ERROR", "MON004", target, line,
                            "_DevModeStruct() must be defined exactly once"))
    return issues


def check_hygiene(files: list[Au3File]) -> list[Issue]:
    issues = []
    for au3 in files:
        for lineno, line in enumerate(au3.lines, start=1):
            # "AutoIt Version: 3.3.16.1" is a version header, not an IP
            if "AutoIt Version" in line or "Version:" in line:
                continue
            for pattern, label in SECRET_PATTERNS:
                if pattern.search(line):
                    issues.append(Issue("ERROR", "SEC001", au3.rel, lineno,
                                        f"possible {label} in source"))
                    break

    for path in sorted(ROOT.rglob("*")):
        if not path.is_file():
            continue
        if any(part in {".git", "__pycache__"} for part in path.parts):
            continue
        rel = path.relative_to(ROOT).as_posix()
        if path.suffix.lower() in FORBIDDEN_SUFFIXES:
            issues.append(Issue("ERROR", "HYG001", rel, 0,
                                "build/temp artifact must not be committed"))
        if path.name.startswith(".env"):
            issues.append(Issue("ERROR", "HYG002", rel, 0,
                                ".env file must never be committed"))
    return issues


def check_file_sizes(files: list[Au3File]) -> list[Issue]:
    issues = []
    for au3 in files:
        count = len(au3.lines)
        if count > 500:
            issues.append(Issue("WARN", "SIZE001", au3.rel, 1,
                                f"{count} lines (>500) - must be split"))
        elif count > 300:
            issues.append(Issue("WARN", "SIZE002", au3.rel, 1,
                                f"{count} lines (>300) - refactor signal"))
    return issues
