#!/usr/bin/env python3
"""Source guards for the AutoIt sources of the offline check suite.

``SourceGuardTests`` asserts that the AutoIt sources keep the guards the
geometry model relies on - monitor index bounds, the DPI query, the single
source of truth for the visible edge. The self-tests of the analyzer rules
live in test_analyzer_rules.py.

Run:  python tests/tools/test_source_guards.py
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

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

    def test_dpi_is_read_from_the_dllcall_result(self):
        # AutoIt does not write a by-reference parameter back into the
        # variable that was passed in - read that way the DPI was 0 for
        # every monitor. The value is in the returned array, at the index
        # of its parameter.
        dpi = read_source(DPI_AWARENESS)
        call = re.search(r"Local (\$\w+) = DllCall\(\"Shcore\.dll\", \"int\", "
                         r"\"GetDpiForMonitor\"", dpi)
        self.assertIsNotNone(call, "the DPI query must keep its result")
        self.assertIn("Return " + call.group(1) + "[3]", dpi)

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

    def test_visualizer_draws_by_the_awareness_of_the_process(self):
        # A per-monitor aware process works on physical rectangles - scaled
        # by the DPI scale, every scaled monitor would be drawn too large.
        # Layout and label have to share the factor.
        layout = read_source(VIS_LAYOUT)
        self.assertIn(
            "If $g_iDpiAwarenessMode = $DPI_AWARENESS_PER_MONITOR_V2 Then Return 1.0",
            layout)
        for text in (layout, read_source(ROOT / "src/modules/VisualizationDraw.au3")):
            self.assertIn("_GetMonitorDrawScale(", text)
            self.assertNotRegex(text, r"\$g_aMonitors\[\w+\]\[[01]\] \* \$g_aMonitorScaling")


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


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    suite.addTests(loader.loadTestsFromTestCase(SourceGuardTests))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
