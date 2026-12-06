#!/usr/bin/env python3
"""Tray menu rule of the offline AutoIt static analyzer.

Own module so that au3_source_guards.py stays under the file-size budget.
"""

from __future__ import annotations

import re

from au3_parser import Au3File, Issue


def _without_comment(line: str) -> str:
    """The line up to its comment; string literals stay as they are."""
    in_string = False
    for index, char in enumerate(line):
        if char == '"':
            in_string = not in_string
        elif char == ";" and not in_string:
            return line[:index]
    return line


def check_tray_menu(programs: dict[str, list[str]], by_rel: dict[str, Au3File]) -> list[Issue]:
    """A click on a tray item must reach the program.

    TrayItemSetOnEvent() only stores the handler. AutoIt calls it while
    TrayOnEventMode is 1; without that option a click only shows up in
    TrayGetMsg(). A menu with neither wiring does nothing - the app lost
    its whole menu including "Beenden" this way, and its main window has
    no close button.
    """
    item = re.compile(r"\bTrayCreate(?:Special)?Item\s*\(", re.IGNORECASE)
    handler = re.compile(r"\bTrayItemSetOnEvent\s*\(", re.IGNORECASE)
    event_mode = re.compile(
        r'\b(?:Opt|AutoItSetOption)\s*\(\s*"TrayOnEventMode"\s*,\s*(1|True)\s*\)',
        re.IGNORECASE)
    polled = re.compile(r"\bTrayGetMsg\s*\(", re.IGNORECASE)

    issues: list[Issue] = []
    for entry, closure in sorted(programs.items()):
        first_item: tuple[str, int] | None = None
        first_handler: tuple[str, int] | None = None
        on_event = polls = False
        for rel in closure:
            au3 = by_rel[rel]
            # Function names come from the comment-free lines, the option from
            # the raw line: strip_code() drops string literals.
            for lineno, line in enumerate(au3.code, start=1):
                if not line.strip():
                    continue
                if first_item is None and item.search(line):
                    first_item = (rel, lineno)
                if first_handler is None and handler.search(line):
                    first_handler = (rel, lineno)
                if event_mode.search(_without_comment(au3.lines[lineno - 1])):
                    on_event = True
                polls = polls or bool(polled.search(line))
        if first_item is None or on_event or polls:
            continue

        if first_handler:
            issues.append(Issue("ERROR", "TRAY001", first_handler[0], first_handler[1],
                                "the tray handlers are never called: the program "
                                'never sets Opt("TrayOnEventMode", 1) and does not '
                                "poll TrayGetMsg()"))
        else:
            issues.append(Issue("ERROR", "TRAY001", first_item[0], first_item[1],
                                "no click on a tray item can reach the program: "
                                'neither Opt("TrayOnEventMode", 1) with '
                                "TrayItemSetOnEvent() nor TrayGetMsg()"))
    return issues
