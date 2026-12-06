#!/usr/bin/env python3
"""Analyzer self-tests of the offline AutoIt static analyzer.

Every rule has to fire on a synthetic violation and stay silent on correct
code - a rule that never matches gives false confidence. The guards over
the real sources live in test_source_guards.py.

Run:  python tests/tools/test_analyzer_rules.py
"""

from __future__ import annotations

import unittest
from pathlib import Path

from au3_parser import Au3File, strip_code
from au3_rules import (
    check_blocks, check_dllcall_byref, check_duplicate_includes, check_short_circuit,
)
from au3_source_guards import check_dpi_awareness, check_monitor_change
from au3_symbol_rules import check_symbols


class AnalyzerRuleTests(unittest.TestCase):
    @staticmethod
    def _sample(source: str) -> Au3File:
        raw = b"\xef\xbb\xbf" + source.encode("utf-8")
        return Au3File(path=Path("sample.au3"), rel="sample.au3", raw=raw,
                       text=source, lines=source.splitlines(),
                       code=strip_code(source))

    def test_dllcall_rule_flags_an_out_parameter_variable(self):
        broken = ('Func _Demo()\n'
                  '    Local $iValue = 0\n'
                  '    DllCall("x.dll", "int", "F", "uint*", $iValue)\n'
                  'EndFunc\n')
        findings = check_dllcall_byref([self._sample(broken)])
        self.assertEqual([f.code for f in findings], ["DLL001"])

    def test_dllcall_rule_accepts_a_literal_and_a_struct(self):
        good = ('Func _Demo()\n'
                '    Local $a = DllCall("x.dll", "int", "F", "uint*", 0, "struct*", $t)\n'
                'EndFunc\n')
        self.assertEqual(check_dllcall_byref([self._sample(good)]), [])

    def test_short_circuit_rule_flags_compound_error_check(self):
        broken = ('Func _Demo()\n'
                  '    Local $a = DllCall("x.dll", "int", "F", "struct*", $t)\n'
                  '    If Not @error And $a[0] Then Return 1\n'
                  'EndFunc\n')
        findings = check_short_circuit([self._sample(broken)])
        self.assertEqual([f.code for f in findings], ["SC001"])

    def test_block_rule_accepts_a_one_line_if_on_two_lines(self):
        good = ('Func _Demo($a, $b)\n'
                '    If $a = 0 Or _\n'
                '       $b = 0 Then Return\n'
                'EndFunc\n')
        self.assertEqual(check_blocks(self._sample(good)), [])

    def test_block_rule_wants_the_end_if_of_a_block_if_on_two_lines(self):
        broken = ('Func _Demo($a, $b)\n'
                  '    If $a = 0 Or _\n'
                  '       $b = 0 Then\n'
                  '        Return\n'
                  'EndFunc\n')
        findings = check_blocks(self._sample(broken))
        self.assertEqual([f.code for f in findings], ["BLK002"])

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
    suite.addTests(loader.loadTestsFromTestCase(AnalyzerRuleTests))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
