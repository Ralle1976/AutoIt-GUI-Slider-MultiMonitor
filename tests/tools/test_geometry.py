#!/usr/bin/env python3
"""Deterministic offline geometry tests for the multi-monitor slider.

Two things are verified here, both without Windows or AutoIt:

1. ``_DevModeStruct()`` in ``MonitorDetection.au3`` is parsed straight out of
   the source and checked against the canonical DEVMODEW layout. This is what
   makes negative monitor coordinates work at all: ``dmPosition`` is a signed
   LONG at offset 76, not an unsigned dword appended at the struct end.

2. The reference model in ``geometry_model.py`` is exercised against monitor
   layouts that contain negative X/Y coordinates - the case that breaks naive
   implementations - and the AutoIt sources are checked for the guards that
   keep the same inputs safe at runtime.

Run:  python tests/tools/test_geometry.py
"""

from __future__ import annotations

import re
import struct
import unittest
from pathlib import Path

from geometry_model import (
    DIRECTIONS, LAYOUTS, VISIBLE_PX, WINDOW,
    clamp_into_monitor, has_adjacent, is_out_of_bounds, monitor_at_point,
    nearest_monitor, slide_out_position, virtual_bounds, visible_sliver,
    visual_index,
)

ROOT = Path(__file__).resolve().parents[2]
MONITOR_DETECTION = ROOT / "src/modules/MonitorDetection.au3"
SLIDER_LOGIC = ROOT / "src/modules/SliderLogic.au3"
GUI_CONTROL = ROOT / "src/modules/GUIControl.au3"
CONFIG = ROOT / "src/modules/ConfigManager.au3"
LOGGING = ROOT / "src/modules/Logging.au3"
VIS_LAYOUT = ROOT / "src/modules/VisualizationLayout.au3"
VIS_MAIN = ROOT / "src/modules/Visualization.au3"

# DEVMODEW member sizes (UTF-16 build, 64-bit pointers)
TYPE_SIZES = {
    "byte": 1, "ubyte": 1, "char": 1,
    "word": 2, "ushort": 2, "short": 2, "wchar": 2,
    "dword": 4, "long": 4, "int": 4, "uint": 4,
    "handle": 8, "hwnd": 8, "ptr": 8, "int64": 8, "uint64": 8,
}


def read_source(path: Path) -> str:
    return path.read_text(encoding="utf-8-sig")


def devmode_layout() -> tuple[dict[str, tuple[str, int]], int]:
    """Return ({member: (type, offset)}, total_size) parsed from the source."""
    text = read_source(MONITOR_DETECTION)
    match = re.search(r"Func\s+_DevModeStruct\s*\(\s*\)(.*?)EndFunc",
                      text, re.DOTALL | re.IGNORECASE)
    if not match:
        raise AssertionError("_DevModeStruct() not found")
    body = match.group(1)

    # The struct definition is a concatenation of "..." literals across lines
    start = body.find("DllStructCreate(")
    if start < 0:
        raise AssertionError("DllStructCreate() call not found")
    depth = 0
    end = start
    for end in range(start + len("DllStructCreate"), len(body)):
        if body[end] == "(":
            depth += 1
        elif body[end] == ")":
            if depth == 0:
                break
            depth -= 1
    fragments = re.findall(r'"([^"]*)"', body[start:end + 1])
    if not fragments:
        raise AssertionError("DllStructCreate() string not found")

    offset = 0
    members: dict[str, tuple[str, int]] = {}
    for raw in "".join(fragments).split(";"):
        field = raw.strip()
        if not field:
            continue
        field_match = re.fullmatch(r"(\w+)\s+(\w+)(?:\[\s*(\d+)\s*\])?", field)
        if not field_match:
            raise AssertionError(f"cannot parse DEVMODEW member: {field!r}")
        kind, name, count = field_match.groups()
        if kind not in TYPE_SIZES:
            raise AssertionError(f"unknown AutoIt type: {kind}")
        members[name] = (kind, offset)
        offset += TYPE_SIZES[kind] * (int(count) if count else 1)
    return members, offset


class DevModeLayoutTests(unittest.TestCase):
    """The DEVMODEW struct must match the Win32 ABI byte for byte."""

    def test_size_is_220_bytes(self):
        _members, size = devmode_layout()
        self.assertEqual(size, 220, "sizeof(DEVMODEW) on x64 is 220 bytes")

    def test_canonical_offsets(self):
        members, _size = devmode_layout()
        expected = {
            "dmDeviceName": 0,
            "dmSpecVersion": 64,
            "dmDriverVersion": 66,
            "dmSize": 68,
            "dmDriverExtra": 70,
            "dmFields": 72,
            "dmPositionX": 76,
            "dmPositionY": 80,
            "dmDisplayOrientation": 84,
            "dmDisplayFixedOutput": 88,
            "dmColor": 92,
            "dmCollate": 100,
            "dmFormName": 102,
            "dmLogPixels": 166,
            "dmBitsPerPel": 168,
            "dmPelsWidth": 172,
            "dmPelsHeight": 176,
            "dmDisplayFlags": 180,
            "dmDisplayFrequency": 184,
            "dmICMMethod": 188,
            "dmPanningHeight": 216,
        }
        for name, offset in expected.items():
            self.assertIn(name, members, f"{name} missing from DEVMODEW")
            self.assertEqual(members[name][1], offset,
                             f"{name} is at {members[name][1]}, expected {offset}")

    def test_position_is_signed(self):
        members, _size = devmode_layout()
        self.assertEqual(members["dmPositionX"][0], "long",
                         "dmPositionX must be signed, monitors left of the "
                         "primary have negative X")
        self.assertEqual(members["dmPositionY"][0], "long",
                         "dmPositionY must be signed, monitors above the "
                         "primary have negative Y")

    def test_position_sits_inside_the_union_not_at_the_end(self):
        members, _size = devmode_layout()
        self.assertLess(members["dmPositionX"][1], members["dmPelsWidth"][1])
        self.assertLess(members["dmPositionY"][1], members["dmLogPixels"][1])

    def test_negative_coordinates_round_trip(self):
        """-1920 must survive encoding when the field is read as signed."""
        raw = struct.pack("<i", -1920)
        self.assertEqual(struct.unpack("<i", raw)[0], -1920)
        unsigned = struct.unpack("<I", raw)[0]
        self.assertEqual(unsigned, 4294965376)
        self.assertGreater(unsigned, 0,
                           "an unsigned read turns -1920 into a huge positive "
                           "value - the original bug")
        self.assertEqual(struct.pack("<I", unsigned), raw)


class SlideGeometryTests(unittest.TestCase):
    """A slid-out window always leaves exactly the configured sliver visible."""

    def test_sliver_is_exactly_visible_pixels(self):
        for name, monitors in LAYOUTS.items():
            for index, monitor in enumerate(monitors, start=1):
                for direction in DIRECTIONS:
                    with self.subTest(layout=name, monitor=index, dir=direction):
                        width, height = visible_sliver(
                            monitor, WINDOW[0], WINDOW[1], direction, VISIBLE_PX)
                        if direction in ("Left", "Right"):
                            self.assertEqual(width, VISIBLE_PX)
                        else:
                            self.assertEqual(height, VISIBLE_PX)

    def test_slide_out_leaves_window_outside_the_monitor(self):
        for name, monitors in LAYOUTS.items():
            for index, monitor in enumerate(monitors, start=1):
                left, top, width, height = monitor
                for direction in DIRECTIONS:
                    with self.subTest(layout=name, monitor=index, dir=direction):
                        win_x, win_y = slide_out_position(
                            monitor, WINDOW[0], WINDOW[1], direction, VISIBLE_PX)
                        if direction == "Left":
                            self.assertLess(win_x, left)
                            self.assertEqual(win_x + WINDOW[0], left + VISIBLE_PX)
                        elif direction == "Right":
                            self.assertEqual(win_x, left + width - VISIBLE_PX)
                        elif direction == "Top":
                            self.assertLess(win_y, top)
                            self.assertEqual(win_y + WINDOW[1], top + VISIBLE_PX)
                        else:
                            self.assertEqual(win_y, top + height - VISIBLE_PX)

    def test_negative_monitor_slide_out_stays_finite(self):
        monitors = LAYOUTS["left_of_primary"]
        win_x, win_y = slide_out_position(monitors[0], 400, 300, "Left", 8)
        self.assertEqual(win_x, -1920 - 400 + 8)
        self.assertEqual(win_y, 0)

    def test_visible_pixel_must_fit_the_window(self):
        for visible in (1, 4, 8, 20):
            self.assertLess(visible, WINDOW[0])
            self.assertLess(visible, WINDOW[1])


class HitTestTests(unittest.TestCase):
    def test_points_inside_negative_monitor(self):
        monitors = LAYOUTS["left_of_primary"]
        self.assertEqual(monitor_at_point(monitors, -1, 500), 1)
        self.assertEqual(monitor_at_point(monitors, -1920, 0), 1)
        self.assertEqual(monitor_at_point(monitors, -1919, 1079), 1)

    def test_boundary_belongs_to_the_next_monitor(self):
        monitors = LAYOUTS["left_of_primary"]
        self.assertEqual(monitor_at_point(monitors, 0, 0), 2)
        self.assertEqual(monitor_at_point(monitors, 2559, 1439), 2)

    def test_points_above_primary(self):
        monitors = LAYOUTS["above_primary"]
        self.assertEqual(monitor_at_point(monitors, 100, -500), 1)
        self.assertEqual(monitor_at_point(monitors, 100, 500), 2)

    def test_outside_falls_back_to_nearest(self):
        monitors = LAYOUTS["left_of_primary"]
        self.assertEqual(monitor_at_point(monitors, -5000, 500), 0)
        self.assertEqual(nearest_monitor(monitors, -5000, 500), 1)
        self.assertEqual(nearest_monitor(monitors, 9000, 500), 2)

    def test_three_screens_all_reachable(self):
        monitors = LAYOUTS["three_screens_negative"]
        self.assertEqual(monitor_at_point(monitors, -1000, -100), 1)
        self.assertEqual(monitor_at_point(monitors, 1000, 700), 2)
        self.assertEqual(monitor_at_point(monitors, 3000, 500), 3)


class AdjacencyTests(unittest.TestCase):
    def test_horizontal_neighbours(self):
        monitors = LAYOUTS["left_of_primary"]
        self.assertEqual(has_adjacent(monitors, 1, "Right"), 2)
        self.assertEqual(has_adjacent(monitors, 2, "Left"), 1)
        self.assertEqual(has_adjacent(monitors, 1, "Left"), 0)
        self.assertEqual(has_adjacent(monitors, 2, "Right"), 0)

    def test_vertical_neighbours(self):
        monitors = LAYOUTS["stacked_with_offset"]
        self.assertEqual(has_adjacent(monitors, 1, "Bottom"), 2)
        self.assertEqual(has_adjacent(monitors, 2, "Top"), 1)
        self.assertEqual(has_adjacent(monitors, 1, "Top"), 0)

    def test_no_neighbour_with_gap(self):
        monitors_with_gap = [(-1920, 0, 1920, 1080), (10, 0, 1920, 1080)]
        self.assertEqual(has_adjacent(monitors_with_gap, 1, "Right"), 0)

    def test_three_screens_chain(self):
        monitors = LAYOUTS["three_screens_negative"]
        self.assertEqual(has_adjacent(monitors, 1, "Right"), 2)
        self.assertEqual(has_adjacent(monitors, 2, "Left"), 1)
        self.assertEqual(has_adjacent(monitors, 2, "Right"), 3)
        self.assertEqual(has_adjacent(monitors, 3, "Left"), 2)


class VirtualDesktopTests(unittest.TestCase):
    def test_bounds_include_negative_origins(self):
        monitors = LAYOUTS["three_screens_negative"]
        left, top, right, bottom = virtual_bounds(monitors)
        self.assertEqual(left, -1920)
        self.assertEqual(top, -200)
        self.assertEqual(right, 4480)
        self.assertEqual(bottom, 1440)

    def test_window_on_negative_monitor_is_not_lost(self):
        monitors = LAYOUTS["left_of_primary"]
        self.assertFalse(is_out_of_bounds(monitors, -1920, 0, 400, 300))
        self.assertFalse(is_out_of_bounds(monitors, -1900, 200, 400, 300))

    def test_window_far_outside_is_detected(self):
        monitors = LAYOUTS["left_of_primary"]
        self.assertTrue(is_out_of_bounds(monitors, -9000, 0, 400, 300))
        self.assertTrue(is_out_of_bounds(monitors, 9000, 0, 400, 300))
        self.assertTrue(is_out_of_bounds(monitors, 0, -9000, 400, 300))


class OrderingTests(unittest.TestCase):
    def test_visual_index_counts_left_neighbours(self):
        monitors = LAYOUTS["three_screens_negative"]
        # Windows index 1 is physically left-most here
        self.assertEqual(visual_index(monitors, 1), 1)
        self.assertEqual(visual_index(monitors, 2), 2)
        self.assertEqual(visual_index(monitors, 3), 3)

    def test_visual_index_with_reversed_windows_order(self):
        monitors = [(0, 0, 2560, 1440), (-1920, 0, 1920, 1080)]
        self.assertEqual(visual_index(monitors, 1), 2)
        self.assertEqual(visual_index(monitors, 2), 1)


class ClampTests(unittest.TestCase):
    def test_target_is_clamped_into_the_monitor(self):
        monitor = (-1920, 0, 1920, 1080)
        self.assertEqual(clamp_into_monitor(monitor, -9999, -9999, 400, 300),
                         (-1920, 0))
        self.assertEqual(clamp_into_monitor(monitor, 9999, 9999, 400, 300),
                         (-1920 + 1920 - 400, 1080 - 300))

    def test_window_larger_than_monitor_does_not_invert(self):
        monitor = (0, 0, 300, 200)
        x, y = clamp_into_monitor(monitor, 50, 50, 800, 600)
        self.assertEqual((x, y), (0, 0))
        self.assertGreaterEqual(x, monitor[0])
        self.assertGreaterEqual(y, monitor[1])

    def test_degenerate_monitor_geometry_is_guarded(self):
        # width/height 0 must not raise (AutoIt guards with > 0 checks)
        self.assertEqual(clamp_into_monitor((0, 0, 0, 0), 0, 0, 400, 300), (0, 0))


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

    def test_visible_edge_has_a_single_source_of_truth(self):
        global_vars = read_source(ROOT / "src/includes/GlobalVars.au3")
        self.assertIn("$g_iVisibleEdgePixels = 8", global_vars)
        auto_slide = read_source(ROOT / "src/modules/AutoSlideMode.au3")
        self.assertIsNone(
            re.search(r"\bGlobal\b[^\n]*\$g_iVisibleEdgePixels", auto_slide),
            "$g_iVisibleEdgePixels must only be declared in GlobalVars.au3")


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    for case in (DevModeLayoutTests, SlideGeometryTests, HitTestTests,
                 AdjacencyTests, VirtualDesktopTests, OrderingTests,
                 ClampTests, SourceGuardTests):
        suite.addTests(loader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
