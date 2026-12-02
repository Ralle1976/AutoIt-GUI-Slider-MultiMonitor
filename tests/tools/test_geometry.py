#!/usr/bin/env python3
"""Deterministic offline geometry tests for the multi-monitor slider.

Two things are verified here, both without Windows or AutoIt:

1. ``_DevModeStruct()`` in ``MonitorDetection.au3`` is parsed straight out of
   the source and checked against the canonical DEVMODEW layout. This is what
   makes negative monitor coordinates work at all: ``dmPosition`` is a signed
   LONG at offset 76, not an unsigned dword appended at the struct end.

2. The slide geometry of the reference model is exercised against monitor
   layouts that contain negative X/Y coordinates - the case that breaks naive
   implementations. The model semantics themselves are covered by
   ``test_geometry_model.py``, the source guards by ``test_source_guards.py``.

Run:  python tests/tools/test_geometry.py
"""

from __future__ import annotations

import re
import struct
import unittest
from pathlib import Path

from geometry_model import (
    DIRECTIONS, LAYOUTS, VISIBLE_PX, WINDOW,
    slide_out_position, visible_sliver,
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
        """-1920 must survive encoding at the offset the source declares."""
        members, _size = devmode_layout()
        self.assertEqual(members["dmPositionX"][0], "long",
                         "dmPositionX must be signed in the AutoIt source")
        self.assertEqual(members["dmPositionY"][0], "long",
                         "dmPositionY must be signed in the AutoIt source")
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
        """The visible edge must stay inside the window - in the model and
        in the AutoIt source that clamps it."""
        auto_slide = read_source(ROOT / "src/modules/AutoSlideMode.au3")
        self.assertIn("_Max(4, _Min(20, $iVisiblePixels))", auto_slide,
                      "the visible edge must be clamped to a usable range")
        for name, monitors in LAYOUTS.items():
            for index, monitor in enumerate(monitors, start=1):
                for direction in DIRECTIONS:
                    with self.subTest(layout=name, monitor=index, dir=direction):
                        width, height = visible_sliver(
                            monitor, WINDOW[0], WINDOW[1], direction, VISIBLE_PX)
                        self.assertLessEqual(width, WINDOW[0])
                        self.assertLessEqual(height, WINDOW[1])


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    for case in (DevModeLayoutTests, SlideGeometryTests):
        suite.addTests(loader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
