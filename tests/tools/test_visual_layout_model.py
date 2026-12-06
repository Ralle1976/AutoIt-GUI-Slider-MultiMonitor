#!/usr/bin/env python3
"""Reference-model tests for the visualizer layout.

The model in visual_layout_model.py is the specification for
src/modules/VisualizationLayout.au3. These tests pin down its semantics: one
common factor for every monitor, the real arrangement of the virtual desktop
(a gap stays a gap, a stacked monitor stays above), the map band between the
subtitle and the legend, hit testing in gaps, and the marker of the slider
window.

Run:  python tests/tools/test_visual_layout_model.py
"""

from __future__ import annotations

import random
import unittest

from geometry_model import LAYOUTS
from visual_layout_model import (
    CANVAS_HEIGHT, CANVAS_WIDTH, FOOTER_PAD, HINT_HEIGHT, INFO_HEIGHT,
    INFO_TOP, INFO_WIDTH, LEGEND_COLUMNS, LEGEND_ROW_HEIGHT, MAP_TOP,
    MARGIN_X, MAX_SCALE, MIN_SCALE, hint_row, hit_test, info_button_rect,
    legend_cells, legend_rows, map_band, park_edge_point, visible_sliver,
    visual_layout, window_marker,
)

# Two monitors with a gap between them
GAP = [(0, 0, 1920, 1080), (3000, 0, 1920, 1080)]
# One above the other
STACKED = [(0, 0, 1920, 1080), (0, 1080, 1920, 1080)]
# Wide primary, a portrait monitor directly above right, a small one behind
# a gap - a mixed arrangement like a real desk
DESK = [(0, 0, 2560, 1440), (2560, -2651, 1440, 2560), (4720, -615, 1440, 900)]

NAMED_LAYOUTS = dict(LAYOUTS, gap=GAP, stacked=STACKED, desk=DESK)

# A small drawn monitor rectangle
RECT = (100.0, 150.0, 92.0, 57.0)


class LayoutTests(unittest.TestCase):
    def test_no_monitor_is_no_layout(self):
        self.assertIsNone(visual_layout([]))
        self.assertIsNone(visual_layout(None))

    def test_gap_between_monitors_stays_a_gap(self):
        rects, scale = visual_layout(GAP)
        gap = rects[1][0] - (rects[0][0] + rects[0][2])
        self.assertAlmostEqual(gap, 1080 * scale)
        self.assertGreater(gap, 20, "the gap must be visible")

    def test_stacked_monitors_stay_stacked(self):
        rects, _scale = visual_layout(STACKED)
        self.assertAlmostEqual(rects[0][0], rects[1][0])
        self.assertAlmostEqual(rects[1][1] - (rects[0][1] + rects[0][3]), 0)

    def test_desk_keeps_offset_and_gap(self):
        rects, scale = visual_layout(DESK)
        self.assertAlmostEqual(rects[1][0] - (rects[0][0] + rects[0][2]), 0)
        self.assertAlmostEqual(rects[1][1] - rects[0][1], -2651 * scale)
        self.assertAlmostEqual(rects[2][0] - (rects[1][0] + rects[1][2]), 720 * scale)

    def test_every_pair_keeps_its_real_offset(self):
        for name, monitors in NAMED_LAYOUTS.items():
            with self.subTest(layout=name):
                rects, scale = visual_layout(monitors)
                for i, (left_i, top_i, width_i, height_i) in enumerate(monitors):
                    self.assertAlmostEqual(rects[i][2], width_i * scale, places=6)
                    self.assertAlmostEqual(rects[i][3], height_i * scale, places=6)
                    for j, (left_j, top_j, _w, _h) in enumerate(monitors):
                        self.assertAlmostEqual(rects[i][0] - rects[j][0],
                                               (left_i - left_j) * scale, places=6)
                        self.assertAlmostEqual(rects[i][1] - rects[j][1],
                                               (top_i - top_j) * scale, places=6)

    def test_random_layouts_keep_offsets(self):
        rng = random.Random(2026)
        for _ in range(50):
            monitors = [(rng.randint(-6000, 6000), rng.randint(-4000, 4000),
                         rng.randint(640, 3840), rng.randint(480, 2160))
                        for _ in range(rng.randint(1, 12))]
            rects, scale = visual_layout(monitors)
            first = monitors[0]
            for rect, (left, top, _w, _h) in zip(rects, monitors):
                self.assertAlmostEqual(rect[0] - rects[0][0], (left - first[0]) * scale,
                                       places=6)
                self.assertAlmostEqual(rect[1] - rects[0][1], (top - first[1]) * scale,
                                       places=6)

    def test_rectangles_stay_inside_the_map_band(self):
        for count in (1, 2, 3, 4, 7, 12):
            monitors = [(i * 1930, (i % 2) * 1100, 1920, 1080) for i in range(count)]
            rects, _scale = visual_layout(monitors)
            top, bottom = map_band(count)
            for x, y, w, h in rects:
                self.assertGreaterEqual(x, MARGIN_X - 1e-6)
                self.assertLessEqual(x + w, CANVAS_WIDTH - MARGIN_X + 1e-6)
                self.assertGreaterEqual(y, top - 1e-6)
                self.assertLessEqual(y + h, bottom + 1e-6)

    def test_the_larger_dimension_limits_the_map(self):
        wide, _scale = visual_layout(GAP)
        self.assertAlmostEqual(wide[0][0], MARGIN_X)
        self.assertAlmostEqual(wide[1][0] + wide[1][2], CANVAS_WIDTH - MARGIN_X)
        tall, _scale = visual_layout([(0, 0, 1080, 3840)])
        top, bottom = map_band(1)
        self.assertAlmostEqual(tall[0][1], top)
        self.assertAlmostEqual(tall[0][1] + tall[0][3], bottom)

    def test_single_monitor_is_centred(self):
        rects, _scale = visual_layout([(0, 0, 1920, 1080)])
        x, y, w, h = rects[0]
        self.assertAlmostEqual(x, (CANVAS_WIDTH - w) / 2)
        top, bottom = map_band(1)
        self.assertAlmostEqual(y, top + ((bottom - top) - h) / 2)

    def test_negative_origins_do_not_matter(self):
        shifted = [(left - 5000, top + 300, w, h) for left, top, w, h in DESK]
        self.assertEqual(visual_layout(shifted)[0], visual_layout(DESK)[0])

    def test_scale_is_clamped(self):
        rects, scale = visual_layout([(0, 0, 200, 100)])
        self.assertEqual(scale, MAX_SCALE)
        self.assertAlmostEqual(rects[0][2], 400.0)
        _rects, scale = visual_layout([(0, 0, 200000, 100)])
        self.assertEqual(scale, MIN_SCALE)

    def test_a_long_row_of_monitors_still_fits(self):
        # Twelve 4K monitors side by side: 46080 px - with a higher limit the
        # map grew wider than the window and was cut off.
        monitors = [(i * 3840, 0, 3840, 2160) for i in range(12)]
        rects, scale = visual_layout(monitors)
        self.assertGreater(scale, MIN_SCALE)
        self.assertGreaterEqual(rects[0][0], MARGIN_X - 1e-6)
        self.assertLessEqual(rects[-1][0] + rects[-1][2], CANVAS_WIDTH - MARGIN_X + 1e-6)


class BandTests(unittest.TestCase):
    def test_legend_rows(self):
        self.assertEqual(legend_rows(0), 0)
        self.assertEqual(legend_rows(1), 1)
        self.assertEqual(legend_rows(3), 1)
        self.assertEqual(legend_rows(4), 2)
        self.assertEqual(legend_rows(12), 4)

    def test_band_starts_below_the_subtitle(self):
        self.assertEqual(map_band(1)[0], MAP_TOP)
        self.assertEqual(map_band(12)[0], MAP_TOP)

    def test_more_monitors_shrink_the_band(self):
        self.assertEqual(map_band(0), (MAP_TOP, CANVAS_HEIGHT - FOOTER_PAD - HINT_HEIGHT))
        one_row = CANVAS_HEIGHT - FOOTER_PAD - LEGEND_ROW_HEIGHT - HINT_HEIGHT
        self.assertEqual(map_band(3), (MAP_TOP, one_row))
        self.assertGreater(map_band(3)[1], map_band(4)[1])
        self.assertEqual(map_band(12), (MAP_TOP, one_row - 3 * LEGEND_ROW_HEIGHT))

    def test_hint_sits_between_map_and_legend(self):
        _top, bottom = map_band(5)
        self.assertEqual(hint_row(5), bottom)
        self.assertEqual(hint_row(5) + HINT_HEIGHT,
                         CANVAS_HEIGHT - FOOTER_PAD - legend_rows(5) * LEGEND_ROW_HEIGHT)

    def test_legend_cells_stay_inside_the_canvas(self):
        column_width = (CANVAS_WIDTH - 2 * MARGIN_X) / LEGEND_COLUMNS
        for count in range(1, 13):
            cells = legend_cells(count)
            self.assertEqual(len(cells), count)
            for index, (x, y) in enumerate(cells):
                self.assertEqual(divmod(index, LEGEND_COLUMNS),
                                 (round((y - (CANVAS_HEIGHT - FOOTER_PAD -
                                              legend_rows(count) * LEGEND_ROW_HEIGHT)) /
                                        LEGEND_ROW_HEIGHT),
                                  round((x - MARGIN_X) / column_width)))
                self.assertGreaterEqual(x, MARGIN_X)
                self.assertLessEqual(x + column_width, CANVAS_WIDTH - MARGIN_X + 1e-9)
                self.assertLessEqual(y + LEGEND_ROW_HEIGHT, CANVAS_HEIGHT - FOOTER_PAD)

    def test_info_button_sits_beside_the_title(self):
        self.assertEqual(info_button_rect(), (CANVAS_WIDTH - MARGIN_X - INFO_WIDTH,
                                              INFO_TOP, INFO_WIDTH, INFO_HEIGHT))
        x, y, w, h = info_button_rect()
        self.assertLessEqual(y + h, MAP_TOP, "must not reach the map")
        self.assertEqual(x + w, CANVAS_WIDTH - MARGIN_X)


class HitTestTests(unittest.TestCase):
    def test_the_centre_hits_its_monitor(self):
        for monitors in (GAP, STACKED, DESK):
            rects, _scale = visual_layout(monitors)
            for index, (x, y, w, h) in enumerate(rects, start=1):
                self.assertEqual(hit_test(rects, x + w / 2, y + h / 2), index)

    def test_a_gap_hits_nothing(self):
        rects, _scale = visual_layout(GAP)
        gap_x = (rects[0][0] + rects[0][2] + rects[1][0]) / 2
        self.assertEqual(hit_test(rects, gap_x, rects[0][1] + rects[0][3] / 2), 0)

    def test_outside_the_map_hits_nothing(self):
        rects, _scale = visual_layout(GAP)
        self.assertEqual(hit_test(rects, 0, 0), 0)
        self.assertEqual(hit_test(rects, CANVAS_WIDTH - 1, CANVAS_HEIGHT - 1), 0)
        self.assertEqual(hit_test(rects, 300, MAP_TOP - 10), 0)

    def test_shared_edge_goes_to_the_monitor_drawn_last(self):
        rects, _scale = visual_layout(STACKED)
        edge_y = rects[0][1] + rects[0][3]
        self.assertEqual(hit_test(rects, rects[0][0] + 10, edge_y), 2)


class MarkerTests(unittest.TestCase):
    def test_marker_follows_the_window(self):
        x, y, w, h = window_marker(RECT, 0.3, 0.2, 0.4, 0.5)
        self.assertAlmostEqual(x, 127.6, places=9)
        self.assertAlmostEqual(y, 161.4, places=9)
        self.assertAlmostEqual(w, 36.8, places=9)
        self.assertAlmostEqual(h, 28.5, places=9)

    def test_parked_marker_hugs_its_edge(self):
        x, _y, w, _h = window_marker(RECT, 0.3, 0.2, 0.4, 0.5, "Left")
        self.assertEqual(x, RECT[0])
        x, _y, w, _h = window_marker(RECT, 0.3, 0.2, 0.4, 0.5, "Right")
        self.assertAlmostEqual(x + w, RECT[0] + RECT[2])
        _x, y, _w, _h = window_marker(RECT, 0.3, 0.2, 0.4, 0.5, "Top")
        self.assertEqual(y, RECT[1])
        _x, y, _w, h = window_marker(RECT, 0.3, 0.2, 0.4, 0.5, "Bottom")
        self.assertAlmostEqual(y + h, RECT[1] + RECT[3])

    def test_an_unknown_side_leaves_the_window_where_it_is(self):
        self.assertEqual(window_marker(RECT, 0.3, 0.2, 0.4, 0.5, "Center"),
                         window_marker(RECT, 0.3, 0.2, 0.4, 0.5))

    def test_marker_never_leaves_the_monitor(self):
        rng = random.Random(7)
        for _ in range(500):
            rel = (rng.uniform(-1, 2), rng.uniform(-1, 2),
                   rng.uniform(0.001, 3), rng.uniform(0.001, 3))
            side = rng.choice([None, "Left", "Right", "Top", "Bottom"])
            x, y, w, h = window_marker(RECT, *rel, side)
            self.assertGreaterEqual(x, RECT[0] - 1e-9)
            self.assertGreaterEqual(y, RECT[1] - 1e-9)
            self.assertLessEqual(x + w, RECT[0] + RECT[2] + 1e-9)
            self.assertLessEqual(y + h, RECT[1] + RECT[3] + 1e-9)

    def test_window_larger_than_the_monitor_covers_it(self):
        self.assertEqual(window_marker(RECT, 0.5, 0.5, 4, 4, "Bottom"), RECT)

    def test_sliver_lies_along_the_parked_edge(self):
        marker = window_marker(RECT, 0.3, 0.2, 0.4, 0.5, "Right")
        x, y, w, h = visible_sliver(marker, "Right", 0.7)
        self.assertEqual(w, 2, "never thinner than two pixels")
        self.assertAlmostEqual(x + w, marker[0] + marker[2])
        self.assertEqual((y, h), (marker[1], marker[3]))
        marker = window_marker(RECT, 0.3, 0.2, 0.4, 0.5, "Top")
        self.assertEqual(visible_sliver(marker, "Top", 3.0),
                         (marker[0], marker[1], marker[2], 3.0))

    def test_sliver_never_exceeds_its_marker(self):
        marker = window_marker(RECT, 0.3, 0.2, 0.01, 0.5, "Left")  # 0.92 px wide
        x, _y, w, _h = visible_sliver(marker, "Left", 0.7)
        self.assertAlmostEqual(x + w, marker[0] + marker[2])

    def test_park_point_on_parked_edge(self):
        # Parked at the right edge of a monitor the middle of the window
        # already lies on the neighbour that shares the edge.
        parked = (1912, 390, 400, 300)
        self.assertEqual(park_edge_point(parked, "Right"), (1912, 540))
        self.assertEqual(park_edge_point(parked, "Left"), (2311, 540))
        self.assertEqual(park_edge_point(parked, "Top"), (2112, 689))
        self.assertEqual(park_edge_point(parked, "Bottom"), (2112, 390))

    def test_unknown_park_side_keeps_middle(self):
        self.assertEqual(park_edge_point((1912, 390, 400, 300), "Center"),
                         (2112, 540))


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    for case in (LayoutTests, BandTests, HitTestTests, MarkerTests):
        suite.addTests(loader.loadTestsFromTestCase(case))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
