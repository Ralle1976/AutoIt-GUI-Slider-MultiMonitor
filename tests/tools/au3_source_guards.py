#!/usr/bin/env python3
"""Source guards of the offline AutoIt static analyzer.

Regression guards for known defect classes (monitor bounds, DPI out-params,
visible edge). The guards over the real sources live in test_source_guards.py,
the self-tests of the analyzer rules in test_analyzer_rules.py.
Split from au3_rules.py to keep each rules module under the file-size budget.
"""

from __future__ import annotations

import re

from au3_parser import Au3File, Issue


def check_regressions(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    issues = []

    # The park target is computed in SlideGeometry.au3; SliderLogic.au3 only
    # animates towards it. Neither may hardcode the visible edge.
    geometry = by_rel.get("src/modules/SlideGeometry.au3")
    slider = by_rel.get("src/modules/SliderLogic.au3")
    for au3 in (geometry, slider):
        if au3 and re.search(r"Local \$iVisiblePixels = 8\b", au3.text):
            issues.append(Issue(
                "ERROR", "REG001", au3.rel, 1,
                "hardcoded 8px visible edge instead of $g_iVisibleEdgePixels"))
    if geometry and "$g_iVisibleEdgePixels" not in geometry.text:
        issues.append(Issue("ERROR", "REG002", geometry.rel, 1,
                            "the park target does not use the configurable "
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


def check_dpi_awareness(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    """The process must declare its DPI awareness - and the UDF must not
    declare it for its host.

    Without an explicit awareness Windows reports the monitor rectangles in
    physical pixels while the window APIs report virtualized ones. Every
    comparison between the two then lands on the wrong pixel - the slide
    target misses and the visible edge cannot be hit.
    """
    issues: list[Issue] = []
    target = "src/modules/DpiAwareness.au3"
    au3 = by_rel.get(target)
    if not au3:
        issues.append(Issue("ERROR", "DPI001", target, 1,
                            "DpiAwareness.au3 is missing - the process never "
                            "declares its DPI awareness"))
        return issues

    if len(re.findall(r"Func\s+_InitDpiAwareness\b", au3.text, re.IGNORECASE)) != 1:
        issues.append(Issue("ERROR", "DPI002", target, 1,
                            "_InitDpiAwareness() must be defined exactly once"))

    if not re.search(r"SetProcessDpiAwarenessContext", au3.text, re.IGNORECASE):
        issues.append(Issue("ERROR", "DPI003", target, 1,
                            "_InitDpiAwareness() must try "
                            "SetProcessDpiAwarenessContext (per-monitor v2)"))

    if not re.search(r"GetDpiForMonitor", au3.text, re.IGNORECASE):
        issues.append(Issue("ERROR", "DPI008", target, 1,
                            "_GetMonitorDpi() must use GetDpiForMonitor - "
                            "the heuristic resolution guess is wrong in "
                            "mixed-DPI setups"))

    main = by_rel.get("src/main.au3")
    if main:
        init = main.text.find("_InitDpiAwareness(")
        if init == -1:
            issues.append(Issue("ERROR", "DPI004", main.rel, 1,
                                "the app must call _InitDpiAwareness() - "
                                "otherwise Windows mixes coordinate spaces"))
        else:
            detect = main.text.find("_GetMonitors(")
            if detect != -1 and init > detect:
                issues.append(Issue("ERROR", "DPI005", main.rel, 1,
                                    "_InitDpiAwareness() must run before the "
                                    "monitor detection"))

    # A UDF must not change the awareness of the host process - that
    # changes the layout of the host. It stays an opt-in function. The
    # check covers both entry points: the include shim and the facade.
    for rel in ("SliderSystem.au3", "src/modules/SliderSystem.au3"):
        lib = by_rel.get(rel)
        if lib and re.search(r"^\s*_InitDpiAwareness\s*\(", lib.text,
                             re.IGNORECASE | re.MULTILINE):
            issues.append(Issue("ERROR", "DPI006", lib.rel, 1,
                                "the UDF must not set the DPI awareness of the "
                                "host process - offer it as an opt-in function"))

    mon = by_rel.get("src/modules/MonitorDetection.au3")
    if mon:
        if "_ScaleMonitorRects(" not in mon.text:
            issues.append(Issue("ERROR", "DPI007", mon.rel, 1,
                                "the monitor rectangles must be converted into "
                                "the coordinate space of the window APIs"))
        else:
            # Der Zaehler muss vor der Umrechnung stehen - sonst laeuft die
            # Schleife in _ScaleMonitorRects() ueber eine leere Liste und
            # die Rechtecke bleiben unveraendert. Geprueft wird der Basic-
            # Pfad, denn dort kommen die Rechtecke aus GetMonitorInfo.
            basic = re.search(r"Func\s+_GetMonitorsBasic\b.*?EndFunc", mon.text,
                              re.DOTALL | re.IGNORECASE)
            if basic:
                body = basic.group(0)
                count_at = body.find("$aMonitors[0][0] = $iMonitorCount")
                scale_at = body.find("_ScaleMonitorRects(")
                if count_at == -1:
                    issues.append(Issue("ERROR", "DPI009", mon.rel, 1,
                                        "the monitor count must be set before "
                                        "_ScaleMonitorRects()"))
                elif scale_at != -1 and count_at > scale_at:
                    issues.append(Issue("ERROR", "DPI009", mon.rel, 1,
                                        "the monitor count must be set before "
                                        "_ScaleMonitorRects() - the conversion "
                                        "would run over an empty list"))

    return issues


def check_monitor_change(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    """A layout change at runtime must be detected and reconciled.

    The monitor geometry is detected once at startup. A monitor that is
    unplugged, plugged in or rearranged afterwards leaves the slider
    aiming at coordinates that no longer exist.
    """
    issues: list[Issue] = []
    target = "src/modules/MonitorChange.au3"
    au3 = by_rel.get(target)
    if not au3:
        issues.append(Issue("ERROR", "MON010", target, 1,
                            "MonitorChange.au3 is missing - a monitor that is "
                            "plugged in or rearranged at runtime is not "
                            "noticed"))
        return issues

    required = (("_ProbeMonitorLayout", "MON011"),
                ("_GetMonitorLayoutFingerprint", "MON012"),
                ("_RefreshMonitorLayout", "MON013"),
                ("_CheckMonitorLayoutChange", "MON014"))
    for name, code in required:
        if len(re.findall(r"Func\s+%s\b" % name, au3.text, re.IGNORECASE)) != 1:
            issues.append(Issue("ERROR", code, target, 1,
                                "%s() must be defined exactly once" % name))

    refresh = re.search(r"Func\s+_RefreshMonitorLayout\b.*?EndFunc", au3.text,
                        re.DOTALL | re.IGNORECASE)
    if refresh and not re.search(r"_GetMonitors\s*\(", refresh.group(0), re.IGNORECASE):
        issues.append(Issue("ERROR", "MON015", target, 1,
                            "_RefreshMonitorLayout() must re-detect the "
                            "monitors with _GetMonitors()"))

    main = by_rel.get("src/main.au3")
    if main and "_CheckMonitorLayoutChange(" not in main.text:
        issues.append(Issue("ERROR", "MON016", main.rel, 1,
                            "the main loop must call "
                            "_CheckMonitorLayoutChange() - WM_DISPLAYCHANGE "
                            "does not arrive in every environment"))

    # One owner for the monitor geometry. A second detection inside the
    # visualizer would update the rectangles but not the physical mapping.
    vis = by_rel.get("src/modules/Visualization.au3")
    if vis:
        update = re.search(r"Func\s+_UpdateVisualization\b.*?EndFunc", vis.text,
                           re.DOTALL | re.IGNORECASE)
        if update and re.search(r"_GetMonitors\s*\(", update.group(0), re.IGNORECASE):
            issues.append(Issue("ERROR", "MON017", vis.rel, 1,
                                "_UpdateVisualization() must not detect the "
                                "monitors itself - MonitorChange.au3 owns the "
                                "monitor geometry"))

    return issues


