#!/usr/bin/env python3
"""Frame rule of the offline AutoIt static analyzer.

The visualizer draws a frame only when the key of the frame changed
(src/modules/VisualizationFrame.au3). That holds only while the key names
every input of the picture: an input it does not name changes the picture,
and no new frame shows it. Whoever adds an input to the drawing adds it to
the key - or to OUTSIDE_KEY below, with the reason why the key can do
without it.

Run through au3_static_analyzer.py; test_frame_rule.py fires the rules on
synthetic programs.
"""

from __future__ import annotations

import re

from au3_file_rules import function_locals
from au3_parser import CALL_RE, VAR_RE, Au3File, Issue, function_spans

KEY = "_visualframekey"
DRAW = "_drawvisualization"
UPDATE = "_updatevisualization"
CLOSE = "_closevisualization"
DRAWN = "g_svisualframedrawn"       # the key of the last frame drawn, in lower case

# Globals the drawing reads that the key leaves out
OUTSIDE_KEY = {
    # Made before the first frame and freed after the last one, or made on
    # the way and kept: they say where a frame goes, not what it shows
    "g_hvisualizergui": "the window of the visualizer",
    "g_hbackbuffer": "the graphics the frame is drawn into",
    "g_hbitmap": "the back buffer",
    "g_hgraphics": "the graphics of the window",
    "g_hpresentbitmap": "the copy of the last complete frame",
    "g_hpresentgraphics": "the graphics the copy goes to",
    "g_hvisscalematrix": "the world transform of the frame",
    "g_hvisidentitymatrix": "the identity, for the text drawn in pixels",
    "g_hfontfamilyui": "the font family, kept from frame to frame",
    "__g_hgdipdll": "the handle of GDI+ (GDIPlus.au3)",
    # Calculated from the monitors and the size of the picture while the
    # frame is drawn (_BuildVisualLayout), both of which the key names
    "g_fscale": "calculated in the frame",
    # _GetMonitorAtPoint reads it only to notice that there are no monitors
    # and to look for some. What the search finds is in $g_aMonitors, which
    # the key names
    "g_imonitorcount": "the count of the monitors the key names",
}

# Functions whose work never reaches the picture, by the start of their name
NO_PICTURE = {
    "_log": "a line of the log is not a pixel of the picture",
    "_getmonitors": "runs only while there are no monitors; what the search "
                    "finds is in $g_aMonitors, which the key names",
}

# Calls that read Windows rather than a variable. The drawing may use one
# only when the key uses it too.
SYSTEM_READS = (
    "wingetpos", "wingetstate", "wingetclient", "mousegetpos", "pixelgetcolor",
    "_winapi_getsystemmetrics",
)

# The update takes the key, draws when it differs from the stored one and
# stores it after the drawing: four statements in a row, nothing between them
WIRED_RE = re.compile(
    r"Local\s+\$(\w+)\s*=\s*" + KEY + r"\(\)\s*\n"
    r"\s*If\s+\$\1\s*=\s*\$" + DRAWN + r"\s+Then\s+Return\s*\n"
    r"\s*" + DRAW + r"\(\)\s*\n"
    r"\s*\$" + DRAWN + r"\s*=\s*\$\1\b",
    re.IGNORECASE)
STORED_RE = re.compile(r"\s*\$" + DRAWN + r"\s*=(?!=)", re.IGNORECASE)
RESET_RE = re.compile(r"\$" + DRAWN + r'\s*=\s*""', re.IGNORECASE)

# (file, first line, last line, name as spelled) of a function
Function = tuple[str, int, int, str]


def _functions(files: list[Au3File]) -> dict[str, Function]:
    """{name in lower case: the function} of the functions of the repository."""
    result: dict[str, Function] = {}
    for au3 in files:
        for name, start, end, _params in function_spans(au3):
            result.setdefault(name.lower(), (au3.rel, start, end, name))
    return result


def _shows(name: str) -> bool:
    """False for a function whose work never reaches the picture."""
    return not any(name.startswith(skip) for skip in NO_PICTURE)


def frame_reached(name: str, functions: dict[str, Function],
                  by_rel: dict[str, Au3File]) -> list[str]:
    """The functions a call reaches, the called one first: every function it
    calls, and every function those call, as long as the repository defines
    them. It stops at the functions that do not show."""
    order = [name] if name in functions else []
    index = 0
    while index < len(order):
        if _shows(order[index]):
            rel, start, end, _spelled = functions[order[index]]
            for line in by_rel[rel].code[start - 1:end]:
                for called in CALL_RE.findall(line):
                    low = called.lower()
                    if low in functions and low not in order:
                        order.append(low)
        index += 1
    return order


def _globals_read(name: str, functions: dict[str, Function], by_rel: dict[str, Au3File],
                  locals_in: dict[str, dict[int, set[str]]]) -> dict[str, tuple[int, str]]:
    """{variable in lower case: (line of its first read, its spelling)} of
    the globals a function reads: what stands behind a $, without its
    parameters and local variables and without constants, which are spelled
    in upper case."""
    rel, start, end, _spelled = functions[name]
    code = by_rel[rel].code
    result: dict[str, tuple[int, str]] = {}
    for lineno in range(start, end + 1):
        for var in VAR_RE.findall(code[lineno - 1]):
            low = var.lower()
            if low in locals_in[rel].get(lineno, ()) or var.upper() == var:
                continue
            result.setdefault(low, (lineno, var))
    return result


def _windows_read(name: str, functions: dict[str, Function],
                  by_rel: dict[str, Au3File]) -> dict[str, tuple[int, str]]:
    """{call in lower case: (line of its first use, its spelling)} of the
    calls of a function that read Windows."""
    rel, start, end, _spelled = functions[name]
    code = by_rel[rel].code
    result: dict[str, tuple[int, str]] = {}
    for lineno in range(start, end + 1):
        for called in CALL_RE.findall(code[lineno - 1]):
            if called.lower() in SYSTEM_READS:
                result.setdefault(called.lower(), (lineno, called))
    return result


def check_frame_key(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    """FRAME001: every global the drawing reads - through every function it
    calls - is read by the key too, or stands in OUTSIDE_KEY. The same for
    the calls that read Windows."""
    functions = _functions(files)
    if DRAW not in functions or KEY not in functions:
        return []
    locals_in = function_locals(files)
    key_reads = set(_globals_read(KEY, functions, by_rel, locals_in))
    key_asks = set(_windows_read(KEY, functions, by_rel))

    issues: list[Issue] = []
    for name in frame_reached(DRAW, functions, by_rel):
        if not _shows(name):
            continue
        rel, _start, _end, spelled = functions[name]
        for var, (lineno, as_spelled) in _globals_read(name, functions, by_rel, locals_in).items():
            if var in key_reads or var in OUTSIDE_KEY:
                continue
            issues.append(Issue(
                "ERROR", "FRAME001", rel, lineno,
                f"the drawing reads ${as_spelled} in {spelled}() and the key of "
                f"the frame does not: the picture would change without a new frame"))
        for asked, (lineno, as_spelled) in _windows_read(name, functions, by_rel).items():
            if asked in key_asks:
                continue
            issues.append(Issue(
                "ERROR", "FRAME001", rel, lineno,
                f"the drawing asks Windows with {as_spelled}() in {spelled}() and "
                f"the key of the frame does not: the picture would change without "
                f"a new frame"))
    return issues


def check_frame_wiring(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    """FRAME002: the update takes the key before the drawing and stores it
    after it, and the close forgets the stored key - else a change is not
    drawn, or the first frame after a new start never is."""
    functions = _functions(files)
    issues: list[Issue] = []
    if UPDATE in functions:
        rel, start, end, spelled = functions[UPDATE]
        if not WIRED_RE.search("\n".join(by_rel[rel].code[start - 1:end])):
            issues.append(Issue(
                "ERROR", "FRAME002", rel, start,
                f"{spelled}() does not take the key of the frame, draw when it "
                f"differs from the stored one and store it after the drawing, "
                f"one statement after the other"))
    if CLOSE in functions:
        rel, start, end, spelled = functions[CLOSE]
        au3 = by_rel[rel]
        # The assignment stands in the comment-free lines; what it assigns
        # only in the raw ones - strip_code() takes string literals away
        stored = [lineno for lineno in range(start, end + 1)
                  if STORED_RE.match(au3.code[lineno - 1])]
        if not any(RESET_RE.search(au3.lines[lineno - 1]) for lineno in stored):
            issues.append(Issue(
                "ERROR", "FRAME002", rel, start,
                f"{spelled}() does not forget the key of the last frame drawn "
                '($g_sVisualFrameDrawn = "")'))
    return issues
