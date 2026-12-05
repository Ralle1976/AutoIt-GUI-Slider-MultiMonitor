#!/usr/bin/env python3
"""Source guards for the park / slide-in lifecycle and the public slider API.

geometry_model.py specifies the geometry, these guards keep the AutoIt
sources wired to it: one owner for the geometry, a park-aware lost-window
rule, and exactly one implementation of the _SliderSystem_* API.
Self-tests live in test_facade_guards.py.
"""

from __future__ import annotations

import re

from au3_parser import ROOT, Au3File, Issue, function_spans, relative_includes

GEOMETRY = "src/modules/SlideGeometry.au3"
SLIDER_LOGIC = "src/modules/SliderLogic.au3"
FACADE = "src/modules/SliderSystem.au3"
ROOT_UDF = "SliderSystem.au3"
MAIN = "src/main.au3"
MONITOR_CHANGE = "src/modules/MonitorChange.au3"

GEOMETRY_FUNCS = ("_GetParkPosition", "_ParkWindow", "_GetSlideInPosition",
                  "_IsRectOutOfBounds", "_GetVisibleExtent")

# Every public function of the UDF. The facade defines exactly these, the
# README reference lists exactly these.
PUBLIC_API = (
    "_SliderSystem_Init", "_SliderSystem_Cleanup",
    "_SliderSystem_SetMode", "_SliderSystem_GetMode",
    "_SliderSystem_EnableAutoSlideIn", "_SliderSystem_EnableVisualizer",
    "_SliderSystem_SlideLeft", "_SliderSystem_SlideRight",
    "_SliderSystem_SlideUp", "_SliderSystem_SlideDown", "_SliderSystem_SlideIn",
    "_SliderSystem_GetCurrentMonitor", "_SliderSystem_IsSlideOut",
    "_SliderSystem_GetSlidePosition", "_SliderSystem_ShowConfig",
    "_SliderSystem_UpdateVisualizer", "_SliderSystem_RefreshMonitors",
)


def _body(au3: Au3File, name: str) -> str:
    match = re.search(r"Func\s+%s\b.*?EndFunc" % re.escape(name), au3.text,
                      re.DOTALL | re.IGNORECASE)
    return match.group(0) if match else ""


def check_slide_lifecycle(files: list[Au3File], by_rel: dict[str, Au3File]) -> list[Issue]:
    """A parked window must stay parked until the user slides it in.

    The lost-window rule used to measure every window against a 100 px
    minimum, so the main loop pulled each slid-out window (8 px visible)
    back within 100 ms - with auto-slide that was an endless loop.
    """
    issues: list[Issue] = []

    if not by_rel.get(GEOMETRY):
        issues.append(Issue("ERROR", "REG010", GEOMETRY, 0,
                            "SlideGeometry.au3 is missing - park targets and "
                            "the lost-window rule live there"))
        return issues

    owners: dict[str, list[str]] = {}
    for au3 in files:
        for name, _start, _end, _params in function_spans(au3):
            if name in GEOMETRY_FUNCS:
                owners.setdefault(name, []).append(au3.rel)
    for name in GEOMETRY_FUNCS:
        if owners.get(name) != [GEOMETRY]:
            issues.append(Issue("ERROR", "REG011", GEOMETRY, 0,
                                f"{name}() must be defined exactly once in "
                                f"{GEOMETRY}, found in {owners.get(name) or 'no file'}"))
    geometry = by_rel[GEOMETRY]
    park = _body(geometry, "_ParkWindow")
    remember_at = park.find("$g_aParkedPos[0] =")
    only_when_in = park.find("If Not $g_bWindowIsOut Then")
    if remember_at == -1 or only_when_in == -1 or only_when_in > remember_at:
        issues.append(Issue("ERROR", "REG013", geometry.rel, 1,
                            "the slide-out must remember the in-position "
                            "only while the window is in - parking again "
                            "from another edge must not overwrite the "
                            "position the slide-in returns to"))
    # The target is stored on every slide-out, also when the window is parked
    # again from another edge.
    store_at = park.find("$g_aParkTarget[0] =")
    block_end = park.find("EndIf")
    if store_at == -1 or block_end == -1 or store_at < block_end:
        issues.append(Issue("ERROR", "REG017", geometry.rel, 1,
                            "the park target must be stored on every "
                            "slide-out - the slide-in returns to the origin "
                            "only while the window stands on it"))
    slide_in = _body(geometry, "_GetSlideInPosition")
    if "$g_aParkTarget" not in slide_in or "_GetParkPosition(" in slide_in:
        issues.append(Issue("ERROR", "REG018", geometry.rel, 1,
                            "the slide-in must compare against the stored "
                            "park target - recomputing it from the current "
                            "monitor misses on a monitor seam"))

    logic = by_rel.get(SLIDER_LOGIC)
    if logic:
        animation = _body(logic, "__PerformSlideAnimation")
        if "$g_iSlideSteps" not in animation:
            issues.append(Issue("ERROR", "REG012", logic.rel, 1,
                                "the slide animation must run "
                                "$g_iSlideSteps steps - the configured "
                                "step count is ignored"))
        if "_ParkWindow(" not in animation:
            issues.append(Issue("ERROR", "REG019", logic.rel, 1,
                                "the slide-out must go through "
                                "_ParkWindow() - otherwise neither the "
                                "origin nor the park target is stored"))
        if "$g_bWindowIsOut" not in _body(logic, "_IsWindowOutOfBounds"):
            issues.append(Issue("ERROR", "REG014", logic.rel, 1,
                                "_IsWindowOutOfBounds() must be park-aware - "
                                "the main loop drags every parked window back in"))
        # The facade passes the @error of a slide through to the host: the
        # slide has to set it on every exit, success included - otherwise the
        # state of the last Win32 call or log line reads as a failure.
        for _match in re.finditer(r"^\s*Return\b(?!\s+SetError\()[^\n]*",
                                  _body(logic, "_SlideWindow"), re.MULTILINE):
            issues.append(Issue("ERROR", "REG020", logic.rel, 1,
                                "_SlideWindow() must return through SetError() "
                                "on every exit - the facade passes its @error "
                                "to the host"))

    # Every caller that pulls a lost window back runs in a loop: a minimized
    # window reports -32000/-32000 and would be "recovered" on every pass.
    for rel, code in ((MAIN, "REG015"), (MONITOR_CHANGE, "REG016")):
        au3 = by_rel.get(rel)
        if au3 and "BitAND(WinGetState($g_hMainGUI), $WIN_STATE_MINIMIZED)" not in au3.text:
            issues.append(Issue("ERROR", code, rel, 1,
                                "the lost-window check must skip minimized "
                                "windows - they report -32000/-32000"))

    return issues


def check_public_api(files: list[Au3File], by_rel: dict[str, Au3File],
                     readme_text: str | None = None) -> list[Issue]:
    """One implementation of the public API, documented in both directions."""
    issues: list[Issue] = []

    defined: dict[str, list[str]] = {}
    for au3 in files:
        for name, _start, _end, _params in function_spans(au3):
            if name.lower().startswith("_slidersystem_"):
                defined.setdefault(name, []).append(au3.rel)
    for name, where in sorted(defined.items()):
        if len(where) > 1:
            issues.append(Issue("ERROR", "API001", where[1], 1,
                                f"{name}() is defined in {len(where)} files "
                                f"({', '.join(where)}) - the public API needs "
                                "exactly one implementation"))

    facade = by_rel.get(FACADE)
    root = by_rel.get(ROOT_UDF)
    if root:
        if FACADE not in [target for target, _line in relative_includes(root)]:
            issues.append(Issue("ERROR", "API002", root.rel, 1,
                                f"the UDF entry point must include {FACADE}"))
        own = [name for name, _s, _e, _p in function_spans(root)]
        if own:
            issues.append(Issue("ERROR", "API003", root.rel, 1,
                                f"the UDF entry point must stay a pure include "
                                f"shim - it defines {', '.join(own)}"))
    elif facade:
        issues.append(Issue("ERROR", "API002", ROOT_UDF, 0,
                            "the UDF entry point is missing"))

    if not facade:
        issues.append(Issue("ERROR", "API004", FACADE, 0,
                            "the facade module is missing - it is the single "
                            "implementation of the public API"))
    else:
        for name in PUBLIC_API:
            if FACADE not in defined.get(name, []):
                issues.append(Issue("ERROR", "API005", facade.rel, 1,
                                    f"{name}() must be defined in the facade"))

    if readme_text is None:
        readme = ROOT / "README.md"
        readme_text = readme.read_text(encoding="utf-8") if readme.is_file() else ""
    documented = set(re.findall(r"(_SliderSystem_\w+)", readme_text))
    for name in sorted(documented):
        if name not in defined:
            issues.append(Issue("ERROR", "API006", "README.md", 1,
                                f"the README documents {name}() - no such function"))
    for name in sorted(defined):
        if name not in documented:
            issues.append(Issue("ERROR", "API007", "README.md", 1,
                                f"{name}() is missing from the README function "
                                "reference"))

    return issues
