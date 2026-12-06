#!/usr/bin/env python3
"""Per-file rules of the offline AutoIt static analyzer: what Au3Check sees
when it checks one file on its own.

Au3Check does not check a program, it checks a file - and knows only what
that file's own include lines bring in, in their order. A function defined
in a module the file does not include is undefined there, whoever else
includes it. A global declared behind the include of a file that uses it is
"possibly used before declaration", and a warning fails a file as well. The
rules per program (au3_symbol_rules.py) cannot see either: both passed here
and failed on the machine with AutoIt.
"""

from __future__ import annotations

import re

from au3_parser import CALL_RE, VAR_RE, Au3File, Issue, function_spans, relative_includes

# Functions that take the name of their handler as a string: Au3Check
# resolves that name like a call
CALLBACK_RE = re.compile(
    r"\b(?:GUISetOnEvent|GUICtrlSetOnEvent|GUIRegisterMsg|TrayItemSetOnEvent|"
    r"TraySetOnEvent|HotKeySet|AdlibRegister|OnAutoItExitRegister)\s*\(([^)]*)\)",
    re.IGNORECASE)
QUOTED_NAME_RE = re.compile(r"['\"]([A-Za-z_]\w*)['\"]")
# A declaration of a global, wherever it stands
GLOBAL_DECL_RE = re.compile(r"^\s*(Global|Const)\b", re.IGNORECASE)
# A declaration at file level: Dim and Static make a global there too
ANY_DECL_RE = re.compile(r"^\s*(Global|Const|Dim|Static)\b", re.IGNORECASE)
DECL_KEYWORD_RE = re.compile(r"^\s*(?:(?:Global|Local|Dim|Static|Const)\s+)+", re.IGNORECASE)
DECLARED_NAME_RE = re.compile(r"^\s*(?:ByRef\s+)?\$(\w+)")


def declared_names(line: str) -> list[str]:
    """The variables a declaration line declares, in lower case: what stands
    behind the keyword and behind every comma of it - not what the
    initializers on the line use."""
    body = DECL_KEYWORD_RE.sub("", line, count=1)
    names: list[str] = []
    depth = 0
    start = 0
    for index, char in enumerate(body):
        if char in "([":
            depth += 1
        elif char in ")]":
            depth -= 1
        elif char == "," and depth == 0:
            names += DECLARED_NAME_RE.findall(body[start:index])
            start = index + 1
    names += DECLARED_NAME_RE.findall(body[start:])
    return [name.lower() for name in names]


def reading_order(rel: str, by_rel: dict[str, Au3File]) -> list[tuple[str, int]]:
    """Every line of the files Au3Check reads for ``rel``, in the order it
    reads them: an include line stands in for the lines of the file it names,
    and every file is read once. Includes in angle brackets come with AutoIt
    and are not in the list."""
    order: list[tuple[str, int]] = []
    if rel not in by_rel:
        return order
    done: set[str] = set()

    def walk(current: str) -> None:
        done.add(current)
        au3 = by_rel[current]
        includes = dict((lineno, target) for target, lineno in relative_includes(au3))
        for lineno in range(1, len(au3.lines) + 1):
            target = includes.get(lineno)
            if target in by_rel and target not in done:
                walk(target)
            order.append((current, lineno))

    walk(rel)
    return order


def check_file_symbols(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    """SYM004: a function of this repository that a file calls - or names as
    a handler - without including a file that defines it."""
    issues = []
    defined_in: dict[str, str] = {}
    for au3 in files:
        for name, line, _end, _params in function_spans(au3):
            defined_in.setdefault(name.lower(), f"{au3.rel}:{line}")

    for au3 in files:
        known: set[str] = set()
        for rel in {rel for rel, _lineno in reading_order(au3.rel, by_rel)}:
            known.update(name.lower() for name, *_rest in function_spans(by_rel[rel]))
        for lineno, line in enumerate(au3.code, start=1):
            called = CALL_RE.findall(line)
            handlers = CALLBACK_RE.findall(au3.lines[lineno - 1])
            called += QUOTED_NAME_RE.findall(" ".join(handlers))
            for name in called:
                low = name.lower()
                if low in defined_in and low not in known:
                    issues.append(Issue(
                        "ERROR", "SYM004", au3.rel, lineno,
                        f"{name}() is defined in {defined_in[low]}, which {au3.rel} "
                        f"does not include when checked on its own"))
    return issues


def function_locals(files: list[Au3File]) -> dict[str, dict[int, set[str]]]:
    """For every file the local variables of the function around each of its
    lines: parameters, loop variables and what Local, Dim or Static name."""
    result: dict[str, dict[int, set[str]]] = {}
    for au3 in files:
        around: dict[int, set[str]] = {}
        for name, start, end, params in function_spans(au3):
            names = {param.lower() for param in VAR_RE.findall(" ".join(params))}
            for line in au3.code[start - 1:end]:
                for loop in re.finditer(r"\bFor\s+\$([A-Za-z_]\w*)", line, re.IGNORECASE):
                    names.add(loop.group(1).lower())
                if re.search(r"\b(?:Local|Dim|Static)\b", line, re.IGNORECASE):
                    names.update(declared_names(line))
            for lineno in range(start, end + 1):
                around[lineno] = names
        result[au3.rel] = around
    return result


def check_declaration_order(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    """VAR002: a global that is used before Au3Check reads its declaration,
    because the file that declares it does so behind the include of the file
    that uses it. Every line is reported once, for the first file that shows
    it."""
    issues = []
    locals_in = function_locals(files)
    variables = {(au3.rel, lineno): [var.lower() for var in VAR_RE.findall(line)]
                 for au3 in files for lineno, line in enumerate(au3.code, start=1)}
    spelling = {var.lower(): var for au3 in files for var in VAR_RE.findall(au3.text)}
    shown: set[tuple[str, int, str]] = set()

    for au3 in files:
        order = reading_order(au3.rel, by_rel)
        place = {spot: number for number, spot in enumerate(order)}
        declared: dict[str, list[int]] = {}
        for rel, lineno in order:
            line = by_rel[rel].code[lineno - 1]
            if ANY_DECL_RE.match(line) and (GLOBAL_DECL_RE.match(line)
                                            or lineno not in locals_in[rel]):
                for var in declared_names(line):
                    declared.setdefault(var, []).append(place[(rel, lineno)])

        for number, (rel, lineno) in enumerate(order):
            names = set(locals_in[rel].get(lineno, ()))
            line = by_rel[rel].code[lineno - 1]
            if ANY_DECL_RE.match(line):
                names.update(declared_names(line))
            for var in variables[(rel, lineno)]:
                if var in names or (rel, lineno, var) in shown:
                    continue
                places = declared.get(var)
                if places and min(places) > number:
                    shown.add((rel, lineno, var))
                    where = order[min(places)]
                    issues.append(Issue(
                        "ERROR", "VAR002", rel, lineno,
                        f"${spelling.get(var, var)} is used before its declaration at "
                        f"{where[0]}:{where[1]} - {au3.rel} reads the declaration behind "
                        f"this use when checked on its own"))
    return issues
