#!/usr/bin/env python3
"""Deterministic offline static analyzer for the AutoIt3 sources.

Runs completely offline (no network, no AutoIt installation required) and
checks what actually breaks this project:

* encoding      - AutoIt reads files without a UTF-8 BOM as ANSI, which turns
                  umlauts and box-drawing characters into mojibake
* includes      - every relative #include must resolve, every included module
                  must be guarded by #include-once
* blocks        - Func/If/While/For/Switch/With must be balanced
* symbols       - per program (resolved include graph): no duplicate functions,
                  no calls to helpers that are never defined
* variables     - no reads of variables that are never declared in that program
* short-circuit - AutoIt does not short-circuit And/Or, so array indexing must
                  never be combined with IsArray()/@error in one condition
* gdi           - every GDI+ object created in a function is disposed there
* regressions   - guards for the bugs fixed in this hardening pass
* hygiene       - no build artifacts, secrets, local user paths or PII

Exit code 0 means every ERROR-level check passed.

Parsing lives in au3_parser.py, the geometry model in geometry_model.py.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

from au3_parser import (
    CALL_RE, ONCE_RE, ROOT, VAR_RE,
    Au3File, Issue,
    build_programs, function_spans, load_files, program_declarations,
    relative_includes,
)

# Helpers that come from AutoIt's own standard includes (never defined here).
STD_UDF_PREFIXES = (
    "_GDIPlus_", "_WinAPI_", "_Array", "_GUICtrl", "_Date", "_File", "_Path",
    "_String", "_Timer_", "_SendMessage", "_Iif", "_Now", "_Color", "_Degree",
)
STD_UDF_NAMES = {"_Max", "_Min", "_Singleton", "_NowCalc", "_NowDate", "_NowTime"}

KEYWORDS = {
    "if", "elseif", "while", "for", "switch", "select", "case", "func",
    "and", "or", "not", "then", "return", "until", "with", "do", "to", "step",
    "redim", "local", "global", "dim", "static", "const", "byref", "in",
}

GDI_TYPES = ("Brush", "Pen", "Font", "StringFormat", "Path", "FontFamily",
             "Graphics", "Bitmap", "Image", "Region")

BLOCK_PAIRS = {
    "if": "endif", "while": "wend", "for": "next", "switch": "endswitch",
    "with": "endwith", "select": "endselect", "func": "endfunc", "do": "until",
}

SECRET_PATTERNS = [
    (re.compile(r"C:\\\\Users\\\\[A-Za-z0-9_.-]+", re.IGNORECASE), "local user path"),
    (re.compile(r"/c/Users/[A-Za-z0-9_.-]+", re.IGNORECASE), "local user path"),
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
            if re.search(r"\bthen\s+\S", low):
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


def check_symbols(programs: dict[str, list[str]], by_rel: dict[str, Au3File]
                  ) -> list[Issue]:
    issues = []
    for entry, closure in sorted(programs.items()):
        defined: dict[str, str] = {}
        for rel in closure:
            for name, line, _end, _params in function_spans(by_rel[rel]):
                key = name.lower()
                if key in defined:
                    issues.append(Issue(
                        "ERROR", "SYM001", rel, line,
                        f"function {name} is already defined at {defined[key]} "
                        f"(program {entry})"))
                else:
                    defined[key] = f"{rel}:{line}"

        for rel in closure:
            au3 = by_rel[rel]
            for lineno, line in enumerate(au3.code, start=1):
                for name in CALL_RE.findall(line):
                    low = name.lower()
                    if low in KEYWORDS or low in defined:
                        continue
                    if not name.startswith("_"):
                        continue
                    if name.startswith(STD_UDF_PREFIXES) or name in STD_UDF_NAMES:
                        continue
                    issues.append(Issue(
                        "ERROR", "SYM002", rel, lineno,
                        f"call to undefined helper {name}() in program {entry}"))
    return issues


def check_variables(programs: dict[str, list[str]], by_rel: dict[str, Au3File]
                    ) -> list[Issue]:
    issues = []
    for entry, closure in sorted(programs.items()):
        declared, globals_set = program_declarations(closure, by_rel)
        for rel in closure:
            au3 = by_rel[rel]
            for name, start, end, params in function_spans(au3):
                local_set: set[str] = set()
                for param in params:
                    local_set |= set(VAR_RE.findall(param))

                for idx in range(start - 1, min(end, len(au3.code))):
                    line = au3.code[idx]
                    for loop in re.finditer(
                            r"\bFor\s+\$([A-Za-z_]\w*)", line, re.IGNORECASE):
                        local_set.add(loop.group(1))
                    if re.search(r"\b(?:Local|Static|Dim)\b", line, re.IGNORECASE):
                        for var in VAR_RE.findall(line):
                            local_set.add(var)

                for idx in range(start - 1, min(end, len(au3.code))):
                    for var in VAR_RE.findall(au3.code[idx]):
                        if var in local_set or var in globals_set or var in declared:
                            continue
                        # AutoIt standard constants ($WS_*, $GUI_*, $FO_*,
                        # $WM_*, ...) come from the <...> includes and are
                        # always fully upper case.
                        if var.upper() == var:
                            continue
                        issues.append(Issue(
                            "ERROR", "VAR001", rel, idx + 1,
                            f"${var} used in {name}() but never declared "
                            f"(program {entry})"))
    return issues


def check_short_circuit(files: list[Au3File]) -> list[Issue]:
    """AutoIt evaluates both sides of And/Or - array indexing must be guarded
    by a separate IsArray()/error check, never combined in one condition."""
    issues = []
    array_pattern = re.compile(
        r"IsArray\(\$(\w+)\)\s+(?:Or|And)\s+\$\1\s*\[", re.IGNORECASE)
    error_pattern = re.compile(r"@error\s+Or\s+\$\w+\s*\[", re.IGNORECASE)
    for au3 in files:
        for lineno, line in enumerate(au3.code, start=1):
            if array_pattern.search(line) or error_pattern.search(line):
                issues.append(Issue(
                    "ERROR", "SC001", au3.rel, lineno,
                    "AutoIt does not short-circuit And/Or - index the array "
                    "only after a separate IsArray()/error check"))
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


def check_regressions(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    issues = []

    slider = by_rel.get("src/modules/SliderLogic.au3")
    if slider:
        if re.search(r"Local \$iVisiblePixels = 8\b", slider.text):
            issues.append(Issue(
                "ERROR", "REG001", slider.rel, 1,
                "hardcoded 8px visible edge instead of $g_iVisibleEdgePixels"))
        if "$g_iVisibleEdgePixels" not in slider.text:
            issues.append(Issue("ERROR", "REG002", slider.rel, 1,
                                "slide animation does not use the configurable "
                                "visible edge"))

    for au3 in files:
        for lineno, line in enumerate(au3.code, start=1):
            if "BitShift($lParam, 16)" in line and "BitAND" not in line:
                issues.append(Issue(
                    "ERROR", "REG003", au3.rel, lineno,
                    "mouse coordinates must mask the high word: "
                    "BitAND(BitShift($lParam, 16), 0xFFFF)"))

    vis = by_rel.get("src/modules/Visualization.au3")
    if vis:
        close_src = re.search(r"Func\s+_CloseVisualization.*?EndFunc", vis.text,
                             re.DOTALL | re.IGNORECASE)
        if close_src and "$g_hBackBuffer = 0" not in close_src.group(0):
            issues.append(Issue("ERROR", "REG004", vis.rel, 1,
                                "_CloseVisualization must zero its GDI+ handles "
                                "to prevent double dispose"))

    draw = by_rel.get("src/modules/VisualizationDraw.au3")
    if draw:
        creates = len(re.findall(r"_GDIPlus_FontFamilyCreate\s*\(", draw.text))
        if creates > 1:
            issues.append(Issue(
                "ERROR", "REG005", draw.rel, 1,
                f"{creates} FontFamilyCreate calls - the family must be created "
                "once via _GetFontFamily()"))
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


def main() -> int:
    files, issues, by_rel = load_files()
    if not files:
        print("no .au3 files found - wrong working directory?")
        return 1

    programs = build_programs(files, by_rel)

    issues += check_encoding(files)
    issues += check_includes(files, by_rel)
    for au3 in files:
        issues += check_blocks(au3)
    issues += check_symbols(programs, by_rel)
    issues += check_variables(programs, by_rel)
    issues += check_short_circuit(files)
    issues += check_gdi_balance(files)
    issues += check_devinfo(files, by_rel)
    issues += check_regressions(files, by_rel)
    issues += check_hygiene(files)
    issues += check_file_sizes(files)

    errors = [issue for issue in issues if issue.level == "ERROR"]
    warnings = [issue for issue in issues if issue.level == "WARN"]

    for issue in errors + warnings:
        print(issue.render())

    print()
    print(f"analyzed {len(files)} AutoIt files in {len(programs)} programs")
    print(f"errors: {len(errors)}  warnings: {len(warnings)}")
    if errors:
        print("RESULT: FAIL")
        return 1
    print("RESULT: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
