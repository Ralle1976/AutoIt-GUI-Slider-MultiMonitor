#!/usr/bin/env python3
"""Reference-model tests for the display environment.

The model in display_env_model.py is the specification for
src/modules/DpiAwareness.au3 and src/modules/MonitorChange.au3. These
tests pin down its semantics: layout fingerprints, the re-assignment of the
active monitor after a layout change, and the coordinate-space mismatch
between the monitor rectangles and the window APIs in a DPI-unaware process.

Run:  python tests/tools/test_display_env.py
"""

from __future__ import annotations

import unittest

from display_env_model import (
    DPI_AWARENESS_PER_MONITOR,
    DPI_AWARENESS_PER_MONITOR_V2,
    DPI_AWARENESS_SYSTEM,
    DPI_AWARENESS_UNAWARE,
    coordinate_scale,
    diff_layouts,
    dpi_scale_factor,
    find_monitor_by_rect,
    font_points,
    is_point_in_monitors,
    layout_fingerprint,
    monitor_at_point,
    monitor_for_window_point,
    physical_virtual_width,
    reconcile,
    reported_dpi,
    scale_monitor_rect,
    scale_monitors,
    scale_point,
    virtual_bounds,
    window_scale,
)

# Two monitors side by side, the left one with a negative origin.
DUAL = [(0, 0, 2560, 1440), (2560, 0, 1920, 1080)]
NEGATIVE = [(-1920, 0, 1920, 1080), (0, 0, 2560, 1440)]
STACKED = [(0, 0, 1920, 1080), (0, 1080, 1920, 1080)]


class FingerprintTests(unittest.TestCase):
    def test_same_layout_yields_same_signature(self):
        self.assertEqual(layout_fingerprint(DUAL), layout_fingerprint(list(DUAL)))

    def test_signature_is_order_sensitive(self):
        # A different order is a different layout - the caller has to
        # re-assign the active monitor in that case.
        self.assertNotEqual(layout_fingerprint(DUAL),
                            layout_fingerprint([DUAL[1], DUAL[0]]))

    def test_empty_layout_has_no_signature(self):
        self.assertEqual(layout_fingerprint([]), "")
        self.assertEqual(layout_fingerprint(None), "")

    def test_every_geometry_change_alters_the_signature(self):
        base = layout_fingerprint(DUAL)
        self.assertNotEqual(base, layout_fingerprint(DUAL + [(4480, 0, 1280, 1024)]))
        self.assertNotEqual(base, layout_fingerprint([DUAL[0]]))
        self.assertNotEqual(base, layout_fingerprint([(0, 0, 2560, 1440),
                                                      (2560, 0, 1920, 1200)]))
        self.assertNotEqual(base, layout_fingerprint([(0, 0, 2560, 1440),
                                                      (2560, 40, 1920, 1080)]))


class DiffTests(unittest.TestCase):
    def test_added_monitor(self):
        delta = diff_layouts(DUAL, DUAL + [(4480, 0, 1280, 1024)])
        self.assertTrue(delta["changed"])
        self.assertEqual(len(delta["added"]), 1)
        self.assertEqual(delta["removed"], [])

    def test_removed_monitor(self):
        delta = diff_layouts(DUAL, [DUAL[0]])
        self.assertTrue(delta["changed"])
        self.assertEqual(len(delta["removed"]), 1)
        self.assertEqual(delta["added"], [])

    def test_reordered_monitor_counts_as_reordered(self):
        delta = diff_layouts(DUAL, [DUAL[1], DUAL[0]])
        self.assertTrue(delta["changed"])
        self.assertTrue(delta["reordered"])
        self.assertEqual(delta["removed"], [])
        self.assertEqual(delta["added"], [])
        self.assertEqual(delta["moved"], [])

    def test_resized_monitor(self):
        delta = diff_layouts(DUAL, [(0, 0, 2560, 1440), (2560, 0, 1920, 1200)])
        self.assertTrue(delta["changed"])
        self.assertEqual(len(delta["resized"]), 1)

    def test_identical_layout_has_no_change(self):
        delta = diff_layouts(DUAL, list(DUAL))
        self.assertFalse(delta["changed"])


class ReconcileTests(unittest.TestCase):
    def test_unchanged_layout_keeps_the_active_monitor(self):
        result = reconcile(2, DUAL, list(DUAL))
        self.assertFalse(result.changed)
        self.assertEqual(result.new_index, 2)
        self.assertFalse(result.must_recenter)

    def test_reordered_layout_follows_the_rectangle(self):
        # The active monitor was index 2; after the swap it is index 1.
        result = reconcile(2, DUAL, [DUAL[1], DUAL[0]])
        self.assertTrue(result.changed)
        self.assertEqual(result.new_index, 1)
        self.assertEqual(result.reason, "rect-match")
        self.assertTrue(result.must_recenter)

    def test_removed_monitor_falls_back_to_the_window_position(self):
        # The active monitor is gone - the window decides where we are now.
        result = reconcile(2, DUAL, [DUAL[0]], window_center=(100, 100))
        self.assertTrue(result.changed)
        self.assertEqual(result.new_index, 1)
        self.assertEqual(result.reason, "window-center")

    def test_removed_monitor_without_window_falls_back_to_primary(self):
        result = reconcile(2, DUAL, [DUAL[0]])
        self.assertEqual(result.new_index, 1)
        self.assertEqual(result.reason, "primary-fallback")

    def test_new_index_is_always_valid(self):
        result = reconcile(9, DUAL, [DUAL[0]])
        self.assertGreaterEqual(result.new_index, 1)
        self.assertLessEqual(result.new_index, 1)

    def test_added_monitor_keeps_the_active_one(self):
        result = reconcile(1, DUAL, DUAL + [(4480, 0, 1280, 1024)])
        self.assertTrue(result.changed)
        self.assertEqual(result.new_index, 1)
        self.assertFalse(result.must_recenter)

    def test_change_summary_is_reported(self):
        result = reconcile(1, DUAL, [DUAL[0]])
        self.assertEqual(result.removed, 1)
        self.assertEqual(result.added, 0)


class FindByRectTests(unittest.TestCase):
    def test_exact_match_is_found(self):
        self.assertEqual(find_monitor_by_rect(DUAL, 2560, 0, 1920, 1080), 2)

    def test_negative_origin_matches(self):
        self.assertEqual(find_monitor_by_rect(NEGATIVE, -1920, 0, 1920, 1080), 1)

    def test_no_match_returns_zero(self):
        self.assertEqual(find_monitor_by_rect(DUAL, 100, 100, 100, 100), 0)


class CoordinateScaleTests(unittest.TestCase):
    def test_per_monitor_aware_needs_no_conversion(self):
        for mode in (DPI_AWARENESS_PER_MONITOR, DPI_AWARENESS_PER_MONITOR_V2):
            self.assertEqual(coordinate_scale(mode, 2987, 4480, DUAL), 1.0)

    def test_system_aware_is_not_converted(self):
        self.assertEqual(coordinate_scale(DPI_AWARENESS_SYSTEM, 2987, 4480, DUAL), 1.0)

    def test_unaware_process_uses_the_measured_factor(self):
        # 4480 physical pixels at 150% are 2987 logical pixels.
        scale = coordinate_scale(DPI_AWARENESS_UNAWARE, 2987, 4480, DUAL)
        self.assertAlmostEqual(scale, 2987 / 4480)

    def test_matching_widths_mean_identical_spaces(self):
        self.assertEqual(coordinate_scale(DPI_AWARENESS_UNAWARE, 4480, 4480, DUAL), 1.0)

    def test_implausible_factors_are_rejected(self):
        # A ratio outside the plausible display-scale range is a sign that
        # the two measurements do not belong together.
        self.assertEqual(coordinate_scale(DPI_AWARENESS_UNAWARE, 9000, 4480, DUAL), 1.0)
        self.assertEqual(coordinate_scale(DPI_AWARENESS_UNAWARE, 100, 4480, DUAL), 1.0)

    def test_invalid_measurements_are_rejected(self):
        self.assertEqual(coordinate_scale(DPI_AWARENESS_UNAWARE, 0, 4480, DUAL), 1.0)
        self.assertEqual(coordinate_scale(DPI_AWARENESS_UNAWARE, 2987, 0, DUAL), 1.0)
        self.assertEqual(coordinate_scale(DPI_AWARENESS_UNAWARE, 2987, 4480, []), 1.0)

    def test_physical_virtual_width_matches_the_union(self):
        self.assertEqual(physical_virtual_width(DUAL), 4480)
        self.assertEqual(physical_virtual_width(NEGATIVE), 4480)
        self.assertEqual(physical_virtual_width(STACKED), 1920)


class ScaledGeometryTests(unittest.TestCase):
    def test_rect_is_scaled_component_wise(self):
        self.assertEqual(scale_monitor_rect((2560, 0, 1920, 1080), 0.5),
                         (1280, 0, 960, 540))

    def test_negative_origin_keeps_its_sign(self):
        left, top, width, height = scale_monitor_rect((-1920, -200, 1920, 1080), 0.5)
        self.assertEqual(left, -960)
        self.assertEqual(top, -100)
        self.assertLess(left, 0)

    def test_point_in_monitors_respects_the_scale(self):
        # 2000 window pixels are past the virtualised right edge of the
        # first monitor: with the scale the point belongs to the second
        # monitor, without it to the first one.
        scale = 2987 / 4480
        self.assertTrue(is_point_in_monitors(2000, 50, DUAL, scale))
        self.assertEqual(monitor_at_point(scale_monitors(DUAL, scale), 2000, 50), 2)
        self.assertEqual(monitor_at_point(DUAL, 2000, 50), 1)

    def test_scaled_borders_match_the_virtualised_border(self):
        scale = 2987 / 4480
        border = scale_point((2560, 0), scale)
        scaled_left = scale_monitor_rect(DUAL[1], scale)[0]
        # The border of the second monitor in window coordinates - the
        # rectangles are rounded to whole pixels, so one pixel is allowed.
        self.assertLessEqual(abs(border[0] - scaled_left), 1.0)
        self.assertTrue(is_point_in_monitors(scaled_left, 10, DUAL, scale))


class WindowPlacementTests(unittest.TestCase):
    def test_window_centre_resolves_to_the_right_monitor(self):
        # The window centre sits just inside the second monitor. Without the
        # coordinate scale the point is compared against the physical
        # rectangles and lands on the wrong monitor.
        scale = 2987 / 4480
        centre = scale_point((2600, 100), scale)
        self.assertEqual(monitor_for_window_point(DUAL, centre, scale), 2)
        self.assertEqual(monitor_for_window_point(DUAL, centre, 1.0), 1)

    def test_per_monitor_aware_needs_no_scale(self):
        centre = (2600, 100)
        self.assertEqual(monitor_for_window_point(DUAL, centre, 1.0), 2)

    def test_negative_layout_resolves_correctly(self):
        scale = 0.5
        centre = scale_point((-100, 100), scale)
        self.assertEqual(monitor_for_window_point(NEGATIVE, centre, scale), 1)

    def test_point_on_the_border_belongs_to_the_next_monitor(self):
        self.assertEqual(monitor_at_point(DUAL, 2560, 0), 2)
        self.assertEqual(monitor_at_point(DUAL, 2559, 0), 1)


class VirtualBoundsTests(unittest.TestCase):
    def test_bounds_with_negative_origin(self):
        self.assertEqual(virtual_bounds(NEGATIVE), (-1920, 0, 2560, 1440))

    def test_bounds_of_a_stacked_layout(self):
        self.assertEqual(virtual_bounds(STACKED), (0, 0, 1920, 2160))


class DpiScaleTests(unittest.TestCase):
    def test_reference_dpi_is_unity(self):
        self.assertEqual(dpi_scale_factor(96), 1.0)

    def test_common_scaling_steps(self):
        self.assertEqual(dpi_scale_factor(120), 1.25)
        self.assertEqual(dpi_scale_factor(144), 1.5)
        self.assertEqual(dpi_scale_factor(168), 1.75)
        self.assertEqual(dpi_scale_factor(192), 2.0)


    def test_window_scale_follows_the_monitor(self):
        # A per-monitor aware process sizes the windows of the app for the
        # monitor they stand on.
        for mode in (DPI_AWARENESS_PER_MONITOR, DPI_AWARENESS_PER_MONITOR_V2):
            self.assertEqual(window_scale(mode, 192), 2.0, mode)
            self.assertEqual(window_scale(mode, 144), 1.5, mode)
            self.assertEqual(window_scale(mode, 96), 1.0, mode)

    def test_window_scale_outside_per_monitor(self):
        # A system aware process is scaled by the system as a whole - there
        # the windows have to keep the system factor.
        self.assertEqual(window_scale(DPI_AWARENESS_SYSTEM, 192, system_dpi=96), 1.0)
        self.assertEqual(window_scale(DPI_AWARENESS_UNAWARE, 192, system_dpi=96), 1.0)
        self.assertEqual(window_scale(DPI_AWARENESS_SYSTEM, 96, system_dpi=120), 1.25)

    def test_window_scale_without_a_measured_dpi(self):
        # A monitor without a DPI falls back to the system factor.
        self.assertEqual(window_scale(DPI_AWARENESS_PER_MONITOR, 0, system_dpi=120), 1.25)

    def test_font_points_grow_with_the_monitor(self):
        # The font of the windows grows with the monitor: twice the points
        # for twice the DPI.
        self.assertEqual(font_points(16, 96), 16)
        self.assertEqual(font_points(16, 192), 32)
        self.assertEqual(font_points(16, 144), 24)
        self.assertEqual(font_points(9, 192), 18)

    def test_font_points_follow_the_screen(self):
        # A screen at 150 %: AutoIt multiplies the points with the scaling of
        # the screen, so a monitor with the DPI of the screen needs the
        # points it always needed - a monitor with more DPI needs more.
        self.assertEqual(font_points(16, 144, screen_scale=1.5), 16)
        self.assertAlmostEqual(font_points(16, 192, screen_scale=1.5), 21.333, places=2)


class VisualizerDpiTests(unittest.TestCase):
    def test_reported_dpi_depends_on_the_process(self):
        for mode in (DPI_AWARENESS_PER_MONITOR, DPI_AWARENESS_PER_MONITOR_V2):
            self.assertEqual(reported_dpi(mode, 144), 144)
        self.assertEqual(reported_dpi(DPI_AWARENESS_SYSTEM, 144, system_dpi=120), 120)
        self.assertEqual(reported_dpi(DPI_AWARENESS_UNAWARE, 144), 96)

    def test_reported_dpi_is_uniform_outside_per_monitor(self):
        # One common factor for a whole layout cannot distort its proportions.
        for mode in (DPI_AWARENESS_UNAWARE, DPI_AWARENESS_SYSTEM):
            answers = {reported_dpi(mode, dpi, system_dpi=120) for dpi in (96, 120, 144)}
            self.assertEqual(len(answers), 1, mode)


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    for case in (FingerprintTests, DiffTests, ReconcileTests, FindByRectTests,
                 CoordinateScaleTests, ScaledGeometryTests, WindowPlacementTests,
                 VirtualBoundsTests, DpiScaleTests, VisualizerDpiTests):
        suite.addTests(loader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
