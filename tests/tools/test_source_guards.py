#!/usr/bin/env python3
"""Source guards for the AutoIt sources of the offline check suite.

``SourceGuardTests`` asserts that the AutoIt sources keep the guards the
models rely on - monitor index bounds, the DPI query, the single source of
truth for the visible edge. The guards over the visualizer live in
test_visualizer_guards.py, the self-tests of the analyzer rules in
test_analyzer_rules.py.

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
DPI_AWARENESS = ROOT / "src/modules/DpiAwareness.au3"
MONITOR_CHANGE = ROOT / "src/modules/MonitorChange.au3"
MAIN = ROOT / "src/main.au3"
MAIN_WINDOW = ROOT / "src/modules/MainWindow.au3"
SLIDER_SYSTEM = ROOT / "src/modules/SliderSystem.au3"
LIBRARY = ROOT / "SliderSystem.au3"


def read_source(path: Path) -> str:
    return path.read_text(encoding="utf-8-sig")


def body(text: str, name: str) -> str:
    match = re.search(r"Func\s+" + name + r"\b.*?EndFunc", text,
                      re.DOTALL | re.IGNORECASE)
    return match.group(0) if match else ""


def create_calls(text: str) -> list[tuple[str, list[str]]]:
    """Name and arguments of every GUICreate/GUICtrlCreate call in ``text``.

    A call may spread over lines: AutoIt continues a line behind a ``_``
    that stands alone before the line break.
    """
    text = re.sub(r"(?<=\s)_[ \t]*(?=\r?\n)", "", text)
    calls = []
    for match in re.finditer(r"\b(GUI(?:Ctrl)?Create\w*)\(", text):
        depth, start, args = 1, match.end(), []
        for index in range(match.end(), len(text)):
            char = text[index]
            if char == "(":
                depth += 1
            elif char == ")":
                depth -= 1
                if depth == 0:
                    args.append(text[start:index])
                    break
            elif char == "," and depth == 1:
                args.append(text[start:index])
                start = index + 1
        calls.append((match.group(1), args))
    return calls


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

    def test_window_sizes_carry_the_display_scaling(self):
        # The sizes were pixels while AutoIt draws a font in points by the
        # DPI of the process: at 200 % display scaling the title of the
        # main window ran into its buttons.
        window = body(read_source(MAIN_WINDOW), "_CreateMainGUI")
        self.assertTrue(window, "the main window is built in MainWindow.au3")
        self.assertNotIn("Func _CreateMainGUI(", read_source(GUI_CONTROL))
        config = body(read_source(SLIDER_SYSTEM), "_SliderSystem_ShowConfig")
        for name, args in create_calls(window) + create_calls(config):
            if name == "GUICreate":
                sizes = args[1:3]        # width and height behind the title
            else:
                sizes = args[1:5]        # x, y, width and height
            self.assertEqual(len(sizes), 2 if name == "GUICreate" else 4, f"{name}: a size is missing")
            for size in sizes:
                self.assertTrue(size.strip().startswith("_ScaleGui("),
                                f"{name}: {size.strip()} does not carry the display scaling")


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    suite.addTests(loader.loadTestsFromTestCase(SourceGuardTests))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
