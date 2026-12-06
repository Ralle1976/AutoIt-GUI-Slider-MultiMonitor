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
from au3_source_guards import check_dpi_awareness, check_monitor_change
from au3_symbol_rules import check_symbols
from au3_symbol_rules import NATIVE_FUNCTIONS, NATIVE_PREFIXES

ROOT = Path(__file__).resolve().parents[2]
MONITOR_DETECTION = ROOT / "src/modules/MonitorDetection.au3"
SLIDER_LOGIC = ROOT / "src/modules/SliderLogic.au3"
GUI_CONTROL = ROOT / "src/modules/GUIControl.au3"
CONFIG = ROOT / "src/modules/ConfigManager.au3"
LOGGING = ROOT / "src/modules/Logging.au3"
VIS_LAYOUT = ROOT / "src/modules/VisualizationLayout.au3"
VIS_MAIN = ROOT / "src/modules/Visualization.au3"
DPI_AWARENESS = ROOT / "src/modules/DpiAwareness.au3"
MONITOR_CHANGE = ROOT / "src/modules/MonitorChange.au3"
MAIN = ROOT / "src/main.au3"
LIBRARY = ROOT / "SliderSystem.au3"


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
        # Die DPI-Abfrage hat einen Besitzer - die Handles werden dort
        # gelesen, nicht mehr im Visualizer.
        self.assertIn("$g_aMonitorHandles[$iMonitor]",
                      read_source(DPI_AWARENESS))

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
        dpi = read_source(DPI_AWARENESS)
        # Without collected handles the array has row 0 only; ">=" is the
        # first index behind the last one.
        self.assertIn(
            "If $iMonitor < 1 Or $iMonitor >= UBound($g_aMonitorHandles) Then Return 0",
            dpi)
        self.assertNotRegex(dpi, r"UBound\(\$g_aMonitorHandles\)\s*-\s*1",
                            "the last monitor must stay reachable for DPI queries")

    def test_dpi_call_passes_out_parameters_as_variables(self):
        # The DPI query lives in DpiAwareness.au3 - there the awareness of
        # the process is known as well.
        dpi = read_source(DPI_AWARENESS)
        self.assertIn('"uint*", $iDpiX', dpi)
        self.assertNotRegex(dpi, r'"uint\*",\s*0',
                            "a literal out-parameter is a NULL pointer")

    def test_visualizer_reads_the_dpi_from_the_dpi_module(self):
        layout = read_source(VIS_LAYOUT)
        self.assertIn("_GetMonitorDpi($iMonitor)", layout)
        self.assertNotIn("GetDpiForMonitor", layout,
                         "the DPI query has a single owner")

    def test_no_array_index_next_to_an_error_check(self):
        layout = read_source(VIS_LAYOUT)
        self.assertIsNone(
            re.search(r"(?:Not\s+)?@error\s+(?:Or|And)\s+(?:Not\s+)?\$\w+\s*\[",
                      layout),
            "AutoIt evaluates both operands - index the DllCall result only "
            "after a separate error check")

    def test_physical_resolution_fallback_covers_the_last_monitor(self):
        # The basic detection leaves the details array at its row 0: a ">="
        # bound read row 1 of it and ended the process on a layout change.
        layout = read_source(VIS_LAYOUT)
        self.assertIn(
            "If UBound($g_aMonitorDetails) > $i And UBound($g_aMonitorDetails, 2) >= 6 Then",
            layout)


    def test_visible_edge_has_a_single_source_of_truth(self):
        global_vars = read_source(ROOT / "src/includes/GlobalVars.au3")
        self.assertIn("$g_iVisibleEdgePixels = 8", global_vars)
        auto_slide = read_source(ROOT / "src/modules/AutoSlideMode.au3")
        self.assertIsNone(
            re.search(r"\bGlobal\b[^\n]*\$g_iVisibleEdgePixels", auto_slide),
            "$g_iVisibleEdgePixels must only be declared in GlobalVars.au3")


    def test_dpi_awareness_is_initialised_before_the_monitors(self):
        text = read_source(MAIN)
        self.assertLess(text.index("_InitDpiAwareness()"),
                        text.index("_GetMonitors()"))

    def test_library_does_not_force_the_dpi_awareness(self):
        # The UDF may offer it, but must not call it on its own - that
        # would change the layout of the host process.
        text = read_source(LIBRARY)
        self.assertNotRegex(text, r"^\s*_InitDpiAwareness\s*\(",
                            "the UDF must not set the awareness of its host")

    def test_monitor_rectangles_are_converted_to_the_window_space(self):
        self.assertIn("_ScaleMonitorRects($aMonitors, $fScale)",
                      read_source(MONITOR_DETECTION))

    def test_monitor_count_is_set_before_the_conversion(self):
        # Die Schleife in _ScaleMonitorRects() laeuft ueber $aMonitors[0][0]
        text = read_source(MONITOR_DETECTION)
        self.assertLess(text.index("$aMonitors[0][0] = $iMonitorCount"),
                        text.index("_ScaleMonitorRects("))

    def test_monitor_layout_is_polled_in_the_main_loop(self):
        self.assertIn("_CheckMonitorLayoutChange()", read_source(MAIN))

    def test_layout_refresh_re_detects_the_monitors(self):
        text = read_source(MONITOR_CHANGE)
        refresh = re.search(r"Func\s+_RefreshMonitorLayout\b.*?EndFunc", text,
                             re.DOTALL | re.IGNORECASE)
        self.assertIsNotNone(refresh)
        self.assertIn("_GetMonitors()", refresh.group(0))

    def test_visualizer_does_not_detect_monitors_itself(self):
        text = read_source(VIS_MAIN)
        update = re.search(r"Func\s+_UpdateVisualization\b.*?EndFunc", text,
                           re.DOTALL | re.IGNORECASE)
        self.assertIsNotNone(update)
        self.assertNotIn("_GetMonitors(", update.group(0))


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

    def test_symbol_rule_flags_hallucinated_non_underscore_api(self):
        # SYM003: a non-underscore call that is neither a known AutoIt
        # built-in nor defined in the program must be reported
        broken = ('Func _Demo()\n'
                  '    Local $b = RegisterWindowProc("WM_DISPLAYCHANGE", "_Cb", 0)\n'
                  '    If $b Then Return 1\n'
                  'EndFunc\n')
        programs = {"sample.au3": ["sample.au3"]}
        findings = check_symbols(programs, {"sample.au3": self._sample(broken)})
        self.assertEqual([f.code for f in findings], ["SYM003"])

    def test_symbol_rule_accepts_native_and_defined_helpers(self):
        good = ('Func _Demo()\n'
                '    Local $b = GUIRegisterMsg($WM_DISPLAYCHANGE, "_OnMonitorLayoutChanged")\n'
                '    _LogInfo("x")\n'
                'EndFunc\n'
                'Func _LogInfo($s)\n'
                '    Return 0\n'
                'EndFunc\n')
        programs = {"sample.au3": ["sample.au3"]}
        by_rel = {"sample.au3": self._sample(good)}
        self.assertEqual(check_symbols(programs, by_rel), [])

    def test_symbol_rule_still_flags_undefined_underscore_helper(self):
        # SYM002 regression guard: the module split did not weaken the old rule
        broken = ('Func _Demo()\n'
                  '    _NeverDefined()\n'
                  'EndFunc\n')
        programs = {"sample.au3": ["sample.au3"]}
        findings = check_symbols(programs, {"sample.au3": self._sample(broken)})
        self.assertEqual([f.code for f in findings], ["SYM002"])

    @staticmethod
    def _by_rel(**sources) -> dict[str, Au3File]:
        """Build a by_rel mapping from keyword arguments."""
        mapping = {}
        for rel, source in sources.items():
            raw = b"\xef\xbb\xbf" + source.encode("utf-8")
            mapping[rel.replace("__", "/")] = Au3File(
                path=Path(rel.replace("__", "/")), rel=rel.replace("__", "/"),
                raw=raw, text=source, lines=source.splitlines(),
                code=strip_code(source))
        return mapping

    def test_dpi_rule_flags_a_missing_awareness_module(self):
        findings = check_dpi_awareness([], {})
        self.assertEqual([f.code for f in findings], ["DPI001"])

    def test_dpi_rule_flags_a_missing_awareness_call(self):
        mapping = self._by_rel(**{
            "src__modules__DpiAwareness.au3":
                'Func _InitDpiAwareness()\n'
                '    DllCall("user32.dll", "bool", "SetProcessDpiAwarenessContext", "ptr", $h)\n'
                'EndFunc\n',
            "src__main.au3": 'Func _Main()\nEndFunc\n',
        })
        findings = check_dpi_awareness([], mapping)
        self.assertIn("DPI004", [f.code for f in findings])

    def test_dpi_rule_flags_an_awareness_after_the_detection(self):
        mapping = self._by_rel(**{
            "src__modules__DpiAwareness.au3":
                'Func _InitDpiAwareness()\n'
                '    DllCall("user32.dll", "bool", "SetProcessDpiAwarenessContext", "ptr", $h)\n'
                'EndFunc\n',
            "src__main.au3":
                'Func _Main()\n'
                '    Local $a = _GetMonitors()\n'
                '    _InitDpiAwareness()\n'
                'EndFunc\n',
        })
        findings = check_dpi_awareness([], mapping)
        self.assertIn("DPI005", [f.code for f in findings])

    def test_dpi_rule_flags_a_library_that_forces_the_awareness(self):
        forcing = ('Func _SliderSystem_Init($h)\n'
                   '    _InitDpiAwareness()\n'
                   'EndFunc\n')
        for rel in ("SliderSystem.au3", "src__modules__SliderSystem.au3"):
            with self.subTest(library=rel):
                mapping = self._by_rel(**{
                    "src__modules__DpiAwareness.au3":
                        'Func _InitDpiAwareness()\n'
                        '    DllCall("user32.dll", "bool", "SetProcessDpiAwarenessContext", "ptr", $h)\n'
                        'EndFunc\n',
                    "src__main.au3":
                        'Func _Main()\n'
                        '    _InitDpiAwareness()\n'
                        '    Local $a = _GetMonitors()\n'
                        'EndFunc\n',
                    rel: forcing,
                })
                findings = check_dpi_awareness([], mapping)
                self.assertIn("DPI006", [f.code for f in findings])

    def test_dpi_rule_flags_a_conversion_before_the_count(self):
        mapping = self._by_rel(**{
            "src__modules__DpiAwareness.au3":
                'Func _InitDpiAwareness()\n'
                '    DllCall("user32.dll", "bool", "SetProcessDpiAwarenessContext", "ptr", $h)\n'
                '    DllCall("Shcore.dll", "int", "GetDpiForMonitor", "handle", $m, "int", 0, "uint*", $a, "uint*", $b)\n'
                'EndFunc\n',
            "src__main.au3":
                'Func _Main()\n'
                '    _InitDpiAwareness()\n'
                '    Local $a = _GetMonitors()\n'
                'EndFunc\n',
            "src__modules__MonitorDetection.au3":
                'Func _GetMonitorsBasic()\n'
                '    _ScaleMonitorRects($aMonitors, $fScale)\n'
                '    $aMonitors[0][0] = $iMonitorCount\n'
                'EndFunc\n',
            "SliderSystem.au3": 'Func _SliderSystem_Init($h)\nEndFunc\n',
        })
        findings = check_dpi_awareness([], mapping)
        self.assertIn("DPI009", [f.code for f in findings])

    def test_dpi_rule_accepts_a_correct_setup(self):
        mapping = self._by_rel(**{
            "src__modules__DpiAwareness.au3":
                'Func _InitDpiAwareness()\n'
                '    DllCall("user32.dll", "bool", "SetProcessDpiAwarenessContext", "ptr", $h)\n'
                '    DllCall("Shcore.dll", "int", "GetDpiForMonitor", "handle", $m, "int", 0, "uint*", $a, "uint*", $b)\n'
                'EndFunc\n',
            "src__main.au3":
                'Func _Main()\n'
                '    _InitDpiAwareness()\n'
                '    Local $a = _GetMonitors()\n'
                'EndFunc\n',
            "src__modules__MonitorDetection.au3":
                'Func _GetMonitorsBasic()\n'
                '    $aMonitors[0][0] = $iMonitorCount\n'
                '    _ScaleMonitorRects($aMonitors, $fScale)\n'
                'EndFunc\n',
            "SliderSystem.au3": 'Func _SliderSystem_Init($h)\nEndFunc\n',
        })
        findings = check_dpi_awareness([], mapping)
        self.assertEqual(findings, [])

    def test_monitor_change_rule_flags_a_missing_module(self):
        findings = check_monitor_change([], {})
        self.assertEqual([f.code for f in findings], ["MON010"])

    def test_monitor_change_rule_flags_a_refresh_without_detection(self):
        mapping = self._by_rel(**{
            "src__modules__MonitorChange.au3":
                'Func _ProbeMonitorLayout()\nEndFunc\n'
                'Func _GetMonitorLayoutFingerprint($a)\nEndFunc\n'
                'Func _RefreshMonitorLayout()\n'
                '    $g_iCurrentScreenNumber = 1\n'
                'EndFunc\n'
                'Func _CheckMonitorLayoutChange()\nEndFunc\n',
            "src__main.au3": 'Func _Main()\n    _CheckMonitorLayoutChange()\nEndFunc\n',
        })
        findings = check_monitor_change([], mapping)
        self.assertIn("MON015", [f.code for f in findings])

    def test_monitor_change_rule_flags_a_missing_poll(self):
        mapping = self._by_rel(**{
            "src__modules__MonitorChange.au3":
                'Func _ProbeMonitorLayout()\nEndFunc\n'
                'Func _GetMonitorLayoutFingerprint($a)\nEndFunc\n'
                'Func _RefreshMonitorLayout()\n'
                '    Local $a = _GetMonitors()\n'
                'EndFunc\n'
                'Func _CheckMonitorLayoutChange()\nEndFunc\n',
            "src__main.au3": 'Func _Main()\nEndFunc\n',
        })
        findings = check_monitor_change([], mapping)
        self.assertIn("MON016", [f.code for f in findings])

    def test_monitor_change_rule_flags_a_second_detection_owner(self):
        mapping = self._by_rel(**{
            "src__modules__MonitorChange.au3":
                'Func _ProbeMonitorLayout()\nEndFunc\n'
                'Func _GetMonitorLayoutFingerprint($a)\nEndFunc\n'
                'Func _RefreshMonitorLayout()\n'
                '    Local $a = _GetMonitors()\n'
                'EndFunc\n'
                'Func _CheckMonitorLayoutChange()\nEndFunc\n',
            "src__main.au3": 'Func _Main()\n    _CheckMonitorLayoutChange()\nEndFunc\n',
            "src__modules__Visualization.au3":
                'Func _UpdateVisualization()\n'
                '    Local $a = _GetMonitors()\n'
                'EndFunc\n',
        })
        findings = check_monitor_change([], mapping)
        self.assertIn("MON017", [f.code for f in findings])

    def test_monitor_change_rule_accepts_a_correct_setup(self):
        mapping = self._by_rel(**{
            "src__modules__MonitorChange.au3":
                'Func _ProbeMonitorLayout()\nEndFunc\n'
                'Func _GetMonitorLayoutFingerprint($a)\nEndFunc\n'
                'Func _RefreshMonitorLayout()\n'
                '    Local $a = _GetMonitors()\n'
                'EndFunc\n'
                'Func _CheckMonitorLayoutChange()\nEndFunc\n',
            "src__main.au3": 'Func _Main()\n    _CheckMonitorLayoutChange()\nEndFunc\n',
            "src__modules__Visualization.au3":
                'Func _UpdateVisualization()\n'
                '    _DrawVisualization()\n'
                'EndFunc\n',
        })
        findings = check_monitor_change([], mapping)
        self.assertEqual(findings, [])


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    for case in (SourceGuardTests, AnalyzerRuleTests):
        suite.addTests(loader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
