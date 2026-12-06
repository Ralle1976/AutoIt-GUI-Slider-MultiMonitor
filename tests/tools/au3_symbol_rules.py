#!/usr/bin/env python3
"""Symbol- and declaration-level rules of the offline AutoIt static analyzer.

Split from au3_rules.py to keep each rules module under the file-size budget.
Every check is a pure function over the parsed sources in au3_parser.py.
"""

from __future__ import annotations

import re

from au3_parser import (
    CALL_RE, VAR_RE,
    Au3File, Issue,
    function_spans, program_declarations,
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

# AutoIt built-ins without an underscore prefix. A non-underscore call that
# matches neither these names nor the prefixes is reported by SYM003 -
# this catches hallucinated APIs (e.g. RegisterWindowProc()).
NATIVE_PREFIXES = (
    "GUI", "Tray", "Dll", "Ini", "File", "Dir", "Win", "String", "HotKey",
    "Adlib", "OnAutoIt", "Mouse", "Timer", "Shell", "Tool", "Control", "Pixel",
)
NATIVE_FUNCTIONS = frozenset({
    "Abs", "BitAND", "BitOR", "BitShift", "Call", "ConsoleWrite", "Hex", "Int",
    "IsArray", "IsDeclared", "IsDllStruct", "IsHWnd", "MsgBox", "Number", "Opt",
    "ProcessClose", "ProcessExists", "ProcessList", "Ptr", "Round", "Run",
    "SetError", "Sleep", "Sqrt", "StdoutRead", "UBound",
})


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
                    if name.startswith("_"):
                        if name.startswith(STD_UDF_PREFIXES) or name in STD_UDF_NAMES:
                            continue
                        issues.append(Issue(
                            "ERROR", "SYM002", rel, lineno,
                            f"call to undefined helper {name}() in program {entry}"))
                        continue
                    if name in NATIVE_FUNCTIONS or name.startswith(NATIVE_PREFIXES):
                        continue
                    issues.append(Issue(
                        "ERROR", "SYM003", rel, lineno,
                        f"call to unknown native function {name}() in program {entry}"))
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


