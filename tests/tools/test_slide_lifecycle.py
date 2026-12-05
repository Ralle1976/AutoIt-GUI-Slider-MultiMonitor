#!/usr/bin/env python3
"""Reference-model tests for the park / slide-in lifecycle of a window.

A slid-out ("parked") window keeps only a few pixels on the monitor. The
lost-window rule must leave it alone, a slide-in must bring it back to where
it came from, and a window whose monitor disappeared must still be found.

The model in geometry_model.py is the specification the AutoIt sources are
checked against: SlideGeometry.au3 implements these functions, the source
guards in au3_slide_rules.py keep SliderLogic.au3 wired to them.

Run:  python tests/tools/test_slide_lifecycle.py
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

from geometry_model import (
    DIRECTIONS, LAYOUTS, MIN_VISIBLE, SLIDE_IN_MARGIN, WINDOW,
    is_out_of_bounds, is_rect_out_of_bounds, park_position, park_state,
    slide_in_position, virtual_bounds, visible_extent,
)

ROOT = Path(__file__).resolve().parents[2]
GEOMETRY = ROOT / "src/modules/SlideGeometry.au3"

W, H = WINDOW


def park_cases():
    """Every (layout, monitor, direction): the window starts centred on the
    monitor, ``park`` is its slide-out target."""
    for name, monitors in sorted(LAYOUTS.items()):
        for index, (left, top, width, height) in enumerate(monitors, start=1):
            x = left + (width - W) // 2
            y = top + (height - H) // 2
            for direction in DIRECTIONS:
                park = park_position(monitors, index, x, y, W, H, direction)
                yield name, monitors, index, direction, (x, y), park


def outer_cases():
    """Park targets on the outer edge of the desktop: 8 px of the window are
    visible, the rest hangs into nowhere."""
    for name, monitors, index, direction, origin, park in park_cases():
        if is_out_of_bounds(monitors, *park, W, H):
            yield name, monitors, index, direction, origin, park


def count_visible_pixels(monitors, x, y, w, h, horizontal):
    """Brute-force oracle: number of pixel columns (rows) of the window that
    lie on a monitor."""
    start, length = (x, w) if horizontal else (y, h)
    count = 0
    for t in range(start, start + length):
        for left, top, width, height in monitors:
            on_axis = left <= t < left + width if horizontal else top <= t < top + height
            overlaps = (top < y + h and top + height > y) if horizontal \
                else (left < x + w and left + width > x)
            if on_axis and overlaps:
                count += 1
                break
    return count


class ParkedWindowTests(unittest.TestCase):
    def test_all_park_cases_are_covered(self):
        self.assertEqual(sum(1 for _ in park_cases()), 19 * len(DIRECTIONS))

    def test_parked_window_is_never_lost(self):
        for name, monitors, index, direction, origin, park in park_cases():
            with self.subTest(layout=name, monitor=index, direction=direction):
                self.assertFalse(is_out_of_bounds(monitors, *park, W, H, parked=True))

    def test_outer_edge_targets_need_the_park_state(self):
        """These are the windows the old rule dragged back in: 8 px visible,
        so the plain 100 px rule calls them lost."""
        outer = [(name, index, direction)
                 for name, _monitors, index, direction, _origin, _park in outer_cases()]
        self.assertEqual(len(outer), 52)
        for expected in (("left_of_primary", 1, "Left"), ("left_of_primary", 2, "Right"),
                         ("above_primary", 1, "Top"), ("above_primary", 2, "Bottom"),
                         ("stacked_with_offset", 1, "Top"), ("stacked_with_offset", 2, "Bottom"),
                         ("l_shape", 2, "Bottom"), ("l_shape", 3, "Right")):
            self.assertIn(expected, outer)
        for direction in DIRECTIONS:
            self.assertIn(("single", 1, direction), outer)
        for name, monitors, index, direction, _origin, park in outer_cases():
            with self.subTest(layout=name, monitor=index, direction=direction):
                self.assertTrue(is_out_of_bounds(monitors, *park, W, H))

    def test_parked_window_lost_without_its_monitor(self):
        monitors = LAYOUTS["right_of_primary"]
        park = park_position(monitors, 2, 2700, 300, W, H, "Right")
        self.assertFalse(is_out_of_bounds(monitors, *park, W, H, parked=True))
        self.assertTrue(is_out_of_bounds(monitors[:1], *park, W, H, parked=True))

    def test_parked_window_survives_on_remaining_monitor(self):
        # Parked on the left edge of the monitor that gets unplugged: most of
        # the window hangs over the primary and stays visible there.
        monitors = LAYOUTS["right_of_primary"]
        park = park_position(monitors, 2, 2700, 300, W, H, "Left")
        self.assertEqual(park, (2560 - W + 8, 300))
        self.assertFalse(is_out_of_bounds(monitors[:1], *park, W, H, parked=True))
        self.assertFalse(is_out_of_bounds(monitors[:1], *park, W, H))


class DesktopShapeTests(unittest.TestCase):
    def test_window_in_l_shape_hole_is_lost(self):
        monitors = LAYOUTS["l_shape"]
        x, y = 2600, 1500
        left, top, right, bottom = virtual_bounds(monitors)
        self.assertTrue(left < x and x + W <= right and top < y and y + H <= bottom,
                        "the window is inside the bounding box of the monitors")
        self.assertTrue(is_rect_out_of_bounds(monitors, x, y, W, H))

    def test_window_below_the_short_left_monitor_is_lost(self):
        # Monitor 1 ends at y = 1080, the primary at 1440: the bounding box
        # covers the step, the monitors do not.
        monitors = LAYOUTS["left_of_primary"]
        self.assertTrue(is_rect_out_of_bounds(monitors, -1500, 1150, W, H))

    def test_seam_split_counts_both_sides(self):
        monitors = LAYOUTS["three_screens_negative"]
        # 90 px on the left monitor and 90 px on the primary: 180 px in total
        self.assertEqual(visible_extent(monitors, -90, 300, 180, H, True), 180)
        self.assertFalse(is_rect_out_of_bounds(monitors, -90, 300, 180, H))

    def test_stacked_sliver_is_counted_once(self):
        monitors = LAYOUTS["stacked_with_offset"]
        # both monitors show the same 25 px column of the window
        self.assertEqual(visible_extent(monitors, 1895, 1030, 190, 100, True), 25)
        self.assertTrue(is_rect_out_of_bounds(monitors, 1895, 1030, 190, 100))

    def test_zero_sized_window_is_lost(self):
        monitors = LAYOUTS["single"]
        self.assertTrue(is_rect_out_of_bounds(monitors, 100, 100, 0, 100))
        self.assertTrue(is_rect_out_of_bounds(monitors, 100, 100, 100, 0))
        self.assertFalse(is_rect_out_of_bounds(monitors, 100, 100, 100, 100))

    def test_visible_extent_matches_a_pixel_count(self):
        rects = []
        for name, monitors, index, direction, origin, park in park_cases():
            rects.append((name, monitors, origin))
            rects.append((name, monitors, park))
        for name, monitors, (x, y) in rects:
            for horizontal in (True, False):
                with self.subTest(layout=name, rect=(x, y), horizontal=horizontal):
                    self.assertEqual(
                        visible_extent(monitors, x, y, W, H, horizontal),
                        count_visible_pixels(monitors, x, y, W, H, horizontal))

    def test_union_rule_matches_old_rule_on_rectangles(self):
        def bounding_box_rule(monitors, x, y, w, h):
            v_left, v_top, v_right, v_bottom = virtual_bounds(monitors)
            return (x + w < v_left + MIN_VISIBLE or x > v_right - MIN_VISIBLE
                    or y + h < v_top + MIN_VISIBLE or y > v_bottom - MIN_VISIBLE)

        for name in ("single", "grid_2x2", "stacked_with_offset"):
            monitors = LAYOUTS[name]
            v_left, v_top, v_right, v_bottom = virtual_bounds(monitors)
            xs = (v_left - 500, v_left - 300, v_left - 299, v_left - 99, v_left, v_left + 300,
                  v_right - W - 300, v_right - W - 99, v_right - W, v_right - W + 99,
                  v_right - 100, v_right - 99, v_right, v_right + 500)
            ys = (v_top - 500, v_top - 300, v_top - 299, v_top - 99, v_top, v_top + 300,
                  v_bottom - H - 300, v_bottom - H - 99, v_bottom - H, v_bottom - H + 99,
                  v_bottom - 100, v_bottom - 99, v_bottom, v_bottom + 500)
            for x in xs:
                for y in ys:
                    with self.subTest(layout=name, x=x, y=y):
                        self.assertEqual(is_rect_out_of_bounds(monitors, x, y, W, H),
                                         bounding_box_rule(monitors, x, y, W, H))


class SlideInTests(unittest.TestCase):
    def test_slide_in_returns_to_the_origin(self):
        for name, monitors, index, direction, origin, park in park_cases():
            state = park_state(monitors, index, *origin, W, H, direction)
            with self.subTest(layout=name, monitor=index, direction=direction):
                self.assertEqual(state[1], park)
                self.assertEqual(
                    slide_in_position(monitors, index, *park, W, H, direction, state),
                    origin)

    def test_slide_in_allows_one_pixel_drift(self):
        monitors = LAYOUTS["left_of_primary"]
        state = park_state(monitors, 1, -1000, 300, W, H, "Left")
        px, py = state[1]
        self.assertEqual(
            slide_in_position(monitors, 1, px + 1, py - 1, W, H, "Left", state),
            (-1000, 300))

    def test_moved_while_parked_uses_default_target(self):
        monitors = LAYOUTS["left_of_primary"]
        state = park_state(monitors, 1, -1000, 300, W, H, "Left")
        px, py = state[1]
        self.assertEqual(
            slide_in_position(monitors, 1, px + 40, py, W, H, "Left", state),
            (-1920 + SLIDE_IN_MARGIN, py))

    def test_two_pixels_of_drift_count_as_moved(self):
        monitors = LAYOUTS["left_of_primary"]
        state = park_state(monitors, 1, -1000, 300, W, H, "Top")
        px, py = state[1]
        self.assertEqual(
            slide_in_position(monitors, 1, px, py + 2, W, H, "Top", state),
            (-1000, SLIDE_IN_MARGIN))

    def test_seam_park_survives_a_switched_monitor(self):
        """Parked on the left edge of the second monitor: the centre of the
        window lies on the primary, so the main loop may switch the current
        monitor to it before the slide-in."""
        monitors = LAYOUTS["right_of_primary"]
        state = park_state(monitors, 2, 2700, 300, W, H, "Left")
        park = state[1]
        self.assertLess(park[0] + W // 2, 2560)
        self.assertNotEqual(park_position(monitors, 1, 2700, 300, W, H, "Left"), park)
        self.assertEqual(slide_in_position(monitors, 1, *park, W, H, "Left", state),
                         (2700, 300))

    def test_reparking_keeps_the_first_origin(self):
        monitors = LAYOUTS["single"]
        first = park_state(monitors, 1, 800, 500, W, H, "Left")
        second = park_state(monitors, 1, *first[1], W, H, "Top", first)
        self.assertEqual(second[0], first[0])
        self.assertEqual(slide_in_position(monitors, 1, *second[1], W, H, "Top", second),
                         (800, 500))

    def test_default_target_is_50_px_inside_the_monitor(self):
        for name, monitors, index, direction, _origin, park in park_cases():
            left, top, width, height = monitors[index - 1]
            expected = {
                "Left": (left + SLIDE_IN_MARGIN, park[1]),
                "Right": (left + width - W - SLIDE_IN_MARGIN, park[1]),
                "Top": (park[0], top + SLIDE_IN_MARGIN),
                "Bottom": (park[0], top + height - H - SLIDE_IN_MARGIN),
            }[direction]
            with self.subTest(layout=name, monitor=index, direction=direction):
                self.assertEqual(
                    slide_in_position(monitors, index, *park, W, H, direction), expected)

    def test_slide_in_falls_back_for_lost_origin(self):
        monitors = LAYOUTS["three_screens_negative"]
        state = park_state(monitors, 2, 1000, 500, W, H, "Left",
                           ((-1600, 300, W, H), None))   # origin on the left monitor
        park = state[1]
        remaining = monitors[1:]             # the left monitor is unplugged
        # the parked window still shows its 8 px on the primary ...
        self.assertFalse(is_out_of_bounds(remaining, 1, *park, W, H, parked=True))
        # ... but its origin does not exist any more
        self.assertEqual(
            slide_in_position(remaining, 1, *park, W, H, "Left", state),
            (SLIDE_IN_MARGIN, park[1]))

    def test_origin_survives_a_layout_change(self):
        monitors = LAYOUTS["three_screens_negative"]
        state = park_state(monitors, 2, 1000, 500, W, H, "Left")
        self.assertEqual(
            slide_in_position(monitors[1:], 1, *state[1], W, H, "Left", state),
            (1000, 500))


class SourceBindingTests(unittest.TestCase):
    """The AutoIt sources must use the same numbers as the model."""

    def test_autoit_uses_the_same_thresholds(self):
        source = GEOMETRY.read_text(encoding="utf-8-sig")
        self.assertIn(f"Global Const $MIN_VISIBLE_PIXELS = {MIN_VISIBLE}", source)
        self.assertEqual(len(re.findall(r"[+-] 50\b", source)), 4,
                         "every direction needs the same slide-in margin")
        self.assertEqual(SLIDE_IN_MARGIN, 50)


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    for case in (ParkedWindowTests, DesktopShapeTests, SlideInTests, SourceBindingTests):
        suite.addTests(loader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
