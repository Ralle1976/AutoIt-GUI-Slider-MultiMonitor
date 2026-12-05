#!/usr/bin/env python3
"""Analyzer self-tests for the slide lifecycle and public API guards.

Every rule has to fire on a synthetic violation and stay silent on a correct
setup - a rule that never matches gives false confidence about the code.

Run:  python tests/tools/test_facade_guards.py
"""

from __future__ import annotations

import unittest
from pathlib import Path

from au3_parser import ROOT, Au3File, strip_code
from au3_slide_rules import (
    FACADE, GEOMETRY, MAIN, MONITOR_CHANGE, PUBLIC_API, ROOT_UDF, SLIDER_LOGIC,
    check_public_api, check_slide_lifecycle,
)

GEOMETRY_SOURCE = (
    "#include-once\n"
    "Global Const $MIN_VISIBLE_PIXELS = 100\n"
    "Func _GetParkPosition($iX, $iY, $iW, $iH, $iMonitor, $sSide)\n"
    "    Local $iVisible = $g_iVisibleEdgePixels\n"
    "EndFunc\n"
    "Func _ParkWindow($iX, $iY, $iW, $iH, $iMonitor, $sSide)\n"
    "    If Not $g_bWindowIsOut Then\n"
    "        $g_aParkedPos[0] = $iX\n"
    "    EndIf\n"
    "    Local $aTarget = _GetParkPosition($iX, $iY, $iW, $iH, $iMonitor, $sSide)\n"
    "    $g_aParkTarget[0] = $aTarget[0]\n"
    "    Return $aTarget\n"
    "EndFunc\n"
    "Func _GetSlideInPosition($iX, $iY, $iW, $iH, $iMonitor, $sSide)\n"
    "    Local $bUnmoved = (Abs($g_aParkTarget[0] - $iX) <= 1)\n"
    "EndFunc\n"
    "Func _IsRectOutOfBounds($iX, $iY, $iW, $iH)\n"
    "EndFunc\n"
    "Func _GetVisibleExtent($iX, $iY, $iW, $iH, $bHorizontal)\n"
    "EndFunc\n"
)

ANIMATION = (
    "Func __PerformSlideAnimation($hWindow, $iScreenNum, $sSide, $sInOrOut)\n"
    "    Local $aTarget = _ParkWindow($aWindowPos[0], $iScreenNum, $sSide)\n"
    "    Local $iSteps = $g_iSlideSteps\n"
    "EndFunc\n"
)

LOST_RULE = (
    "Func _IsWindowOutOfBounds($iX, $iY, $iW, $iH)\n"
    "    If $g_bWindowIsOut Then Return False\n"
    "    Return _IsRectOutOfBounds($iX, $iY, $iW, $iH)\n"
    "EndFunc\n"
)

# Every exit sets @error: that is what the facade passes to the host.
SLIDE_WINDOW = (
    "Func _SlideWindow($hWindow)\n"
    "    If $g_bIsAnimating Then Return SetError($ERR_ANIMATION_ACTIVE, 0, False)\n"
    "    Return SetError(0, 0, True)\n"
    "EndFunc\n"
)

MINIMIZED_GUARD = "BitAND(WinGetState($g_hMainGUI), $WIN_STATE_MINIMIZED) = 0 Then\n"

MAIN_LOOP = (
    "Func _MainLoop()\n"
    "    If " + MINIMIZED_GUARD +
    "        _RecoverLostWindow($g_hMainGUI)\n"
    "    EndIf\n"
    "EndFunc\n"
)

REFRESH = (
    "Func _RefreshMonitorLayout()\n"
    "    If IsHWnd($g_hMainGUI) And " + MINIMIZED_GUARD +
    "        _CenterOnMonitor($g_hMainGUI, 1)\n"
    "    EndIf\n"
    "EndFunc\n"
)

ROOT_SOURCE = '#include-once\n#include "src\\modules\\SliderSystem.au3"\n'
README = "".join(f"- `{name}()`\n" for name in PUBLIC_API)


def build(rel: str, source: str) -> Au3File:
    # absolute path: the include resolver works from any working directory
    raw = b"\xef\xbb\xbf" + source.encode("utf-8")
    return Au3File(path=ROOT / rel, rel=rel, raw=raw, text=source,
                   lines=source.splitlines(), code=strip_code(source))


def mapping(**sources: str) -> tuple[list[Au3File], dict[str, Au3File]]:
    files = [build(rel, source) for rel, source in sources.items()]
    return files, {au3.rel: au3 for au3 in files}


def facade_source() -> str:
    return "".join(f"Func {name}()\nEndFunc\n" for name in PUBLIC_API)


def codes(issues) -> list[str]:
    return [issue.code for issue in issues]


class SlideLifecycleRuleTests(unittest.TestCase):
    def run_rule(self, **sources: str) -> list[str]:
        files, by_rel = mapping(**sources)
        return codes(check_slide_lifecycle(files, by_rel))

    def wired(self, **overrides: str) -> dict[str, str]:
        sources = {GEOMETRY: GEOMETRY_SOURCE,
                   SLIDER_LOGIC: ANIMATION + LOST_RULE + SLIDE_WINDOW,
                   MAIN: MAIN_LOOP, MONITOR_CHANGE: REFRESH}
        sources.update(overrides)
        return sources

    def test_accepts_the_wired_implementation(self):
        self.assertEqual(self.run_rule(**self.wired()), [])

    def test_flags_a_missing_geometry_module(self):
        self.assertEqual(self.run_rule(), ["REG010"])

    def test_flags_a_second_geometry_owner(self):
        other = "src/modules/Other.au3"
        findings = self.run_rule(**self.wired(**{other: "Func _GetParkPosition($a)\nEndFunc\n"}))
        self.assertEqual(findings, ["REG011"])

    def test_flags_fixed_animation_steps(self):
        fixed_steps = ANIMATION.replace("$g_iSlideSteps", "10")
        self.assertIn("REG012", self.run_rule(**self.wired(**{SLIDER_LOGIC: fixed_steps + LOST_RULE})))

    def test_flags_an_origin_kept_while_parked(self):
        parked_first = GEOMETRY_SOURCE.replace(
            "    If Not $g_bWindowIsOut Then\n        $g_aParkedPos[0] = $iX\n    EndIf\n",
            "    $g_aParkedPos[0] = $iX\n")
        self.assertEqual(self.run_rule(**self.wired(**{GEOMETRY: parked_first})),
                         ["REG013", "REG017"])

    def test_flags_a_target_stored_only_while_in(self):
        inside = GEOMETRY_SOURCE.replace(
            "        $g_aParkedPos[0] = $iX\n    EndIf\n",
            "        $g_aParkedPos[0] = $iX\n        $g_aParkTarget[0] = 0\n    EndIf\n",
        ).replace("    $g_aParkTarget[0] = $aTarget[0]\n", "")
        self.assertEqual(self.run_rule(**self.wired(**{GEOMETRY: inside})), ["REG017"])

    def test_flags_a_slide_in_that_recomputes(self):
        recompute = GEOMETRY_SOURCE.replace(
            "    Local $bUnmoved = (Abs($g_aParkTarget[0] - $iX) <= 1)\n",
            "    Local $aPark = _GetParkPosition($iX, $iY, $iW, $iH, $iMonitor, $sSide)\n")
        self.assertEqual(self.run_rule(**self.wired(**{GEOMETRY: recompute})), ["REG018"])

    def test_flags_an_animation_bypassing_park(self):
        bypass = ANIMATION.replace("_ParkWindow(", "_GetParkPosition(")
        self.assertIn("REG019", self.run_rule(**self.wired(**{SLIDER_LOGIC: bypass + LOST_RULE})))

    def test_flags_a_park_blind_lost_rule(self):
        blind = LOST_RULE.replace("    If $g_bWindowIsOut Then Return False\n", "")
        self.assertEqual(
            self.run_rule(**self.wired(**{SLIDER_LOGIC: ANIMATION + blind})),
            ["REG014"])

    def test_flags_a_slide_with_undefined_error(self):
        sloppy = SLIDE_WINDOW.replace("Return SetError(0, 0, True)", "Return True")
        self.assertEqual(
            self.run_rule(**self.wired(**{SLIDER_LOGIC: ANIMATION + LOST_RULE + sloppy})),
            ["REG020"])

    def test_flags_no_minimized_guard(self):
        eager = MAIN_LOOP.replace(MINIMIZED_GUARD, "")
        self.assertEqual(self.run_rule(**self.wired(**{MAIN: eager})), ["REG015"])

    def test_flags_a_refresh_without_minimized_guard(self):
        eager = REFRESH.replace(MINIMIZED_GUARD, "")
        self.assertEqual(self.run_rule(**self.wired(**{MONITOR_CHANGE: eager})), ["REG016"])


class PublicApiRuleTests(unittest.TestCase):
    def run_rule(self, readme: str = README, root: str | None = ROOT_SOURCE,
                 **sources: str) -> list[str]:
        # root=None: the UDF entry point does not exist at all
        if root is not None:
            sources[ROOT_UDF] = root
        sources.setdefault(FACADE, facade_source())
        files, by_rel = mapping(**sources)
        return codes(check_public_api(files, by_rel, readme_text=readme))

    def test_accepts_a_single_implementation(self):
        self.assertEqual(self.run_rule(), [])

    def test_flags_a_second_definition(self):
        root = ROOT_SOURCE + "Func _SliderSystem_Init($hGUI)\nEndFunc\n"
        self.assertEqual(self.run_rule(root=root), ["API001", "API003"])

    def test_flags_an_entry_point_without_facade_include(self):
        self.assertEqual(self.run_rule(root="#include-once\n"), ["API002"])

    def test_flags_a_missing_entry_point(self):
        self.assertEqual(self.run_rule(root=None), ["API002"])

    def test_flags_an_entry_point_with_own_code(self):
        root = ROOT_SOURCE + "Func _Helper()\nEndFunc\n"
        self.assertEqual(self.run_rule(root=root), ["API003"])

    def test_flags_a_missing_facade_function(self):
        trimmed = facade_source().replace("Func _SliderSystem_SlideIn()\nEndFunc\n", "")
        findings = self.run_rule(**{FACADE: trimmed}, readme=README.replace(
            "- `_SliderSystem_SlideIn()`\n", ""))
        self.assertEqual(findings, ["API005"])

    def test_flags_a_readme_with_a_missing_function(self):
        self.assertEqual(self.run_rule(readme=README + "- `_SliderSystem_RecoverWindow()`\n"),
                         ["API006"])

    def test_flags_an_undocumented_function(self):
        self.assertEqual(self.run_rule(readme=README.replace(
            "- `_SliderSystem_RefreshMonitors()`\n", "")), ["API007"])


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    for case in (SlideLifecycleRuleTests, PublicApiRuleTests):
        suite.addTests(loader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
