#!/usr/bin/env python3
"""Reference-model tests for the multi-monitor slider.

The model in geometry_model.py is the specification the AutoIt sources are
checked against - these tests pin down its own semantics: hit testing on
shared edges, neighbour detection, virtual desktop bounds with negative
coordinates, monitor ordering and clamping.

Run:  python tests/tools/test_geometry_model.py
"""

from __future__ import annotations

import unittest

from geometry_model import (
    DIRECTIONS, LAYOUTS, VISIBLE_PX, WINDOW,
    clamp_into_monitor, has_adjacent, is_out_of_bounds, monitor_at_point,
    nearest_monitor, slide_out_position, virtual_bounds, visible_sliver,
    visual_index,
)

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


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    for case in (HitTestTests, AdjacencyTests, VirtualDesktopTests, OrderingTests, ClampTests):
        suite.addTests(loader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
