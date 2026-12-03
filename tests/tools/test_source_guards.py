#!/usr/bin/env python3
"""Source guards and analyzer self-tests for the offline check suite.

Two kinds of checks live here:

1. ``SourceGuardTests`` asserts that the AutoIt sources keep the guards the
   geometry model relies on - monitor index bounds, DPI out-parameters, the
   single source of truth for the visible edge.

2. ``AnalyzerRuleTests`` feeds synthetic violations to the analyzer rules.
   A rule that never fires would give false confidence about the code.

Run:  python tests/tools/test_source_guards.py
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

from au3_parser import Au3File, strip_code
from au3_rules import (
    check_dllcall_byref, check_duplicate_includes, check_short_circuit,
)

ROOT = Path(__file__).resolve().parents[2]
MONITOR_DETECTION = ROOT / "src/modules/MonitorDetection.au3"
SLIDER_LOGIC = ROOT / "src/modules/SliderLogic.au3"
GUI_CONTROL = ROOT / "src/modules/GUIControl.au3"
CONFIG = ROOT / "src/modules/ConfigManager.au3"
LOGGING = ROOT / "src/modules/Logging.au3"
VIS_LAYOUT = ROOT / "src/modules/VisualizationLayout.au3"
VIS_MAIN = ROOT / "src/modules/Visualization.au3"


def read_source(path: Path) -> str:
    return path.read_text(encoding="utf-8-sig")


class SourceGuardTests(unittest.TestCase):
    """The AutoIt implementation must keep the guards the model relies on."""

    def test_monitor_count_is_capped(self):
        self.assertIn("If $iMonitorCount > 12 Then",
                      read_source(MONITOR_DETECTION))

    def test_monitor_handles_are_recorded_for_dpi(self):
        self.assertIn("$g_aMonitorHandles[$i] = $hMonitor",
                      read_source(MONITOR_DETECTION))
        self.assertIn("Return $g_aMonitorHandles[$iMonitor]",
                      read_source(VIS_LAYOUT))

    def test_monitor_results_are_checked_before_indexing(self):
        self.assertIn("Func _IsUsableMonitorArray(", read_source(MONITOR_DETECTION))
        self.assertIn("If Not _IsUsableMonitorArray($aMonitors) Then",
                      read_source(ROOT / "src/main.au3"))

    def test_smart_move_guards_zero_geometry(self):
        self.assertIn("If $iFromW <= 0 Or $iFromH <= 0 Then",
                      read_source(GUI_CONTROL))

    def test_slide_modes_require_monitor_data(self):
        text = read_source(GUI_CONTROL)
        self.assertIn("Func _HasMonitorData()", text)
        self.assertGreaterEqual(text.count("If Not _HasMonitorData()"), 6,
                                "every slide mode must be guarded")

    def test_slider_logic_guards_monitor_height(self):
        self.assertIn("If $iCurrentMonitorHeight > 0 And $iNextMonitorHeight > 0",
                      read_source(SLIDER_LOGIC))

    def test_config_values_are_validated(self):
        text = read_source(CONFIG)
        self.assertIn("Func _IsValidPosition(", text)
        self.assertIn("Func _IsValidDirection(", text)

    def test_logging_cannot_open_twice(self):
        self.assertIn("If $g_hLogFile <> -1 Then Return True",
                      read_source(LOGGING))

    def test_visualizer_uses_one_shared_layout(self):
        layout = read_source(VIS_LAYOUT)
        main = read_source(VIS_MAIN)
        self.assertIn("Func _BuildVisualLayout(", layout)
        self.assertIn("_BuildVisualLayout($aRects)", layout,
                      "hit test must use the drawn layout")
        self.assertNotRegex(main, r"Func\s+_GetMonitorAtVisualizerPoint",
                            "the hit test must be defined in the layout module")

    def test_mouse_coordinates_are_masked(self):
        self.assertIn("BitAND(BitShift($lParam, 16), 0xFFFF)",
                      read_source(VIS_MAIN))

    def test_monitor_handle_bound_covers_the_last_monitor(self):
        layout = read_source(VIS_LAYOUT)
        self.assertIn(
            "If $iMonitor < 1 Or $iMonitor > UBound($g_aMonitorHandles) Then Return 0",
            layout)
        self.assertNotRegex(layout, r"UBound\(\$g_aMonitorHandles\)\s*-\s*1",
                            "the last monitor must stay reachable for DPI queries")

    def test_dpi_call_passes_out_parameters_as_variables(self):
        layout = read_source(VIS_LAYOUT)
        self.assertIn('"uint*", $iDpiX', layout)
        self.assertNotRegex(layout, r'"uint\*",\s*0',
                            "a literal out-parameter is a NULL pointer")

    def test_no_array_index_next_to_an_error_check(self):
        layout = read_source(VIS_LAYOUT)
        self.assertIsNone(
            re.search(r"(?:Not\s+)?@error\s+(?:Or|And)\s+(?:Not\s+)?\$\w+\s*\[",
                      layout),
            "AutoIt evaluates both operands - index the DllCall result only "
            "after a separate error check")

    def test_physical_resolution_fallback_covers_the_last_monitor(self):
        layout = read_source(VIS_LAYOUT)
        self.assertIn("If UBound($g_aMonitorDetails) >= $i Then", layout)


    def test_visible_edge_has_a_single_source_of_truth(self):
        global_vars = read_source(ROOT / "src/includes/GlobalVars.au3")
        self.assertIn("$g_iVisibleEdgePixels = 8", global_vars)
        auto_slide = read_source(ROOT / "src/modules/AutoSlideMode.au3")
        self.assertIsNone(
            re.search(r"\bGlobal\b[^\n]*\$g_iVisibleEdgePixels", auto_slide),
            "$g_iVisibleEdgePixels must only be declared in GlobalVars.au3")


class AnalyzerRuleTests(unittest.TestCase):
    """A rule that never matches gives false confidence - every rule has to
    fire on a synthetic violation and stay silent on correct code."""

    @staticmethod
    def _sample(source: str) -> Au3File:
        raw = b"\xef\xbb\xbf" + source.encode("utf-8")
        return Au3File(path=Path("sample.au3"), rel="sample.au3", raw=raw,
                       text=source, lines=source.splitlines(),
                       code=strip_code(source))

    def test_dllcall_rule_flags_literal_out_parameter(self):
        broken = ('Func _Demo()\n'
                  '    DllCall("x.dll", "int", "F", "uint*", 0)\n'
                  'EndFunc\n')
        findings = check_dllcall_byref([self._sample(broken)])
        self.assertEqual([f.code for f in findings], ["NEW001"])

    def test_dllcall_rule_accepts_out_parameter_variable(self):
        good = ('Func _Demo()\n'
                '    Local $iValue = 0\n'
                '    DllCall("x.dll", "int", "F", "uint*", $iValue)\n'
                'EndFunc\n')
        self.assertEqual(check_dllcall_byref([self._sample(good)]), [])

    def test_short_circuit_rule_flags_compound_error_check(self):
        broken = ('Func _Demo()\n'
                  '    Local $a = DllCall("x.dll", "int", "F", "struct*", $t)\n'
                  '    If Not @error And $a[0] Then Return 1\n'
                  'EndFunc\n')
        findings = check_short_circuit([self._sample(broken)])
        self.assertEqual([f.code for f in findings], ["SC001"])

    def test_short_circuit_rule_accepts_separate_error_check(self):
        good = ('Func _Demo()\n'
                '    Local $a = DllCall("x.dll", "int", "F", "struct*", $t)\n'
                '    If Not @error Then\n'
                '        If $a[0] Then Return 1\n'
                '    EndIf\n'
                'EndFunc\n')
        self.assertEqual(check_short_circuit([self._sample(good)]), [])

    def test_duplicate_include_rule_flags_repeated_include(self):
        broken = ('#include-once\n'
                  '#include "GlobalVars.au3"\n'
                  '#include "Constants.au3"\n'
                  '\n'
                  '#include "GlobalVars.au3"\n')
        findings = check_duplicate_includes([self._sample(broken)])
        self.assertEqual([f.code for f in findings], ["INC003"])

    def test_duplicate_include_rule_accepts_distinct_includes(self):
        good = ('#include-once\n'
                '#include "GlobalVars.au3"\n'
                '#include "Constants.au3"\n')
        self.assertEqual(check_duplicate_includes([self._sample(good)]), [])

    def test_duplicate_include_rule_accepts_include_once(self):
        # #include-once is a directive, not a relative include
        good = '#include-once\n#include "GlobalVars.au3"\n'
        self.assertEqual(check_duplicate_includes([self._sample(good)]), [])


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    for case in (SourceGuardTests, AnalyzerRuleTests):
        suite.addTests(loader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
