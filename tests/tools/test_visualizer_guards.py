#!/usr/bin/env python3
"""Source guards for the visualizer.

``VisualizerGuardTests`` asserts that the AutoIt sources of the visualizer
keep the layout the models describe: one shared layout for drawing and hit
testing, one common factor over the real arrangement of the monitors, the
DPI as label text only, and the marker of the slider window inside its
monitor. Texts and window carry the display scaling, the drawing stays in
units of the layout. The guards over the slider core live in
test_source_guards.py.

Run:  python tests/tools/test_visualizer_guards.py
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

from visual_layout_model import (
    FOOTER_PAD, HINT_HEIGHT, INFO_HEIGHT, INFO_TOP, INFO_WIDTH, LEGEND_COLUMNS,
    LEGEND_ROW_HEIGHT, MAP_TOP, MARGIN_X, MAX_SCALE, MIN_SCALE,
)

ROOT = Path(__file__).resolve().parents[2]
LAYOUT = ROOT / "src/modules/VisualizationLayout.au3"
DRAW = ROOT / "src/modules/VisualizationDraw.au3"
VISUALIZER = ROOT / "src/modules/Visualization.au3"


def read_source(path: Path) -> str:
    return path.read_text(encoding="utf-8-sig")


def body(text: str, name: str) -> str:
    match = re.search(r"Func\s+" + name + r"\b.*?EndFunc", text,
                      re.DOTALL | re.IGNORECASE)
    return match.group(0) if match else ""


class VisualizerGuardTests(unittest.TestCase):
    """Drawing, hit testing and the info dialog must share one layout."""

    def test_visualizer_uses_one_shared_layout(self):
        layout = read_source(LAYOUT)
        self.assertIn("Func _BuildVisualLayout(", layout)
        self.assertIn("_BuildVisualLayout($aRects)", layout,
                      "hit test must use the drawn layout")
        self.assertNotRegex(read_source(VISUALIZER),
                            r"Func\s+_GetMonitorAtVisualizerPoint",
                            "the hit test must be defined in the layout module")

    def test_visualizer_maps_real_positions(self):
        # Sorting the monitors into a row without gaps drew a layout nobody
        # has, and a per-monitor size factor let them overlap.
        layout = read_source(LAYOUT)
        self.assertIn("(($g_aMonitors[$i][2] - $iMinX) * $g_fScale)", layout)
        self.assertIn("(($g_aMonitors[$i][3] - $iMinY) * $g_fScale)", layout)
        for text in (layout, read_source(DRAW)):
            self.assertNotIn("_RepositionMonitorsSequentially(", text)
            self.assertNotIn("_GetMonitorDrawScale(", text)
            self.assertNotRegex(text, r"\$g_aMonitors\[\w+\]\[\d\]\s*\*\s*\$g_aMonitorScaling")

    def test_canvas_constants_match_model(self):
        # The AutoIt layout and the Python model describe the same canvas.
        declared = dict(re.findall(r"Global Const \$(VIS_\w+) = ([0-9.]+)",
                                   read_source(LAYOUT)))
        expected = {"VIS_MARGIN": MARGIN_X, "VIS_MAP_TOP": MAP_TOP,
                    "VIS_FOOTER_PAD": FOOTER_PAD, "VIS_LEGEND_COLUMNS": LEGEND_COLUMNS,
                    "VIS_LEGEND_ROW_HEIGHT": LEGEND_ROW_HEIGHT,
                    "VIS_HINT_HEIGHT": HINT_HEIGHT, "VIS_MIN_SCALE": MIN_SCALE,
                    "VIS_MAX_SCALE": MAX_SCALE, "VIS_INFO_TOP": INFO_TOP,
                    "VIS_INFO_WIDTH": INFO_WIDTH, "VIS_INFO_HEIGHT": INFO_HEIGHT}
        self.assertEqual(set(declared), set(expected))
        for name, value in expected.items():
            self.assertEqual(float(declared[name]), float(value), name)

    def test_visualizer_reads_the_dpi_from_the_dpi_module(self):
        layout = read_source(LAYOUT)
        self.assertIn("_GetMonitorDpi($iMonitor)", layout)
        self.assertNotIn("GetDpiForMonitor", layout,
                         "the DPI query has a single owner")

    def test_no_array_index_next_to_an_error_check(self):
        self.assertIsNone(
            re.search(r"(?:Not\s+)?@error\s+(?:Or|And)\s+(?:Not\s+)?\$\w+\s*\[",
                      read_source(LAYOUT)),
            "AutoIt evaluates both operands - index the DllCall result only "
            "after a separate error check")

    def test_physical_resolution_fallback_covers_the_last_monitor(self):
        # The basic detection leaves the details array at its row 0: a ">="
        # bound read row 1 of it and ended the process on a layout change.
        self.assertIn(
            "If UBound($g_aMonitorDetails) > $i And UBound($g_aMonitorDetails, 2) >= 6 Then",
            read_source(LAYOUT))

    def test_mouse_coordinates_are_masked(self):
        self.assertIn("BitAND(BitShift($lParam, 16), 0xFFFF)",
                      read_source(VISUALIZER))

    def test_monitor_details_moved_into_the_legend(self):
        # The resolution text was drawn over the monitor number in small
        # rectangles.
        draw = read_source(DRAW)
        self.assertNotIn("_DrawMonitorResolutionDetailed(", draw)
        self.assertIn("Func _DrawMonitorLegend(", draw)

    def test_info_button_has_one_rectangle(self):
        # Drawing and click handling have to agree on where the button is.
        self.assertIn("Func _GetInfoButtonRect(", read_source(LAYOUT))
        for path in (VISUALIZER, DRAW):
            self.assertIn("_GetInfoButtonRect(", read_source(path))

    def test_parked_marker_stays_inside_its_monitor(self):
        # Outside the monitor rectangle the marker covered a neighbouring
        # monitor or the legend, where nobody can tell which one it belongs to.
        marker = body(read_source(LAYOUT), "_GetWindowMarkerRect")
        self.assertTrue(marker, "the marker geometry must be a pure function")
        self.assertIn("If $iX < $iRectX Then $iX = $iRectX", marker)
        self.assertIn("If $iY + $iH > $iRectY + $iRectH Then", marker)
        draw = read_source(DRAW)
        self.assertIn("_GetWindowMarkerRect(", draw)
        self.assertIn("_GetVisibleSliverRect(", draw)

    def test_parked_marker_on_park_monitor(self):
        # At a shared edge the middle of a parked window lies on the
        # neighbour - the marker was drawn there, away from its visible edge.
        self.assertIn("Func _GetParkEdgePoint(", read_source(LAYOUT))
        self.assertIn("_GetParkEdgePoint($aPos, $g_sWindowIsAt)",
                      body(read_source(DRAW), "_GetWindowMarker"))

    def test_fonts_are_pixels(self):
        # A font in points grew with the DPI of the process: at 200 % display
        # scaling every text was twice its box in the fixed 600x400 layout.
        for path in (DRAW, VISUALIZER):
            self.assertNotIn("_GDIPlus_FontCreate(", read_source(path))
        create = body(read_source(DRAW), "_CreateVisualizerFont")
        self.assertIn('"GdipCreateFont"', create, "no UDF creates a font in pixels")
        self.assertIn("$iPoints * 4 / 3", create, "a point is 4/3 of a pixel at 100 %")
        self.assertRegex(create, r'"int",\s*2,\s*"handle\*",\s*0\)', "unit 2 is the pixel")

    def test_window_and_drawing_keep_step(self):
        # Window, image and texts carry the display scaling, the drawing
        # counts in units of the layout, and the mouse messages come in
        # pixels of the window.
        control = read_source(VISUALIZER)
        init = body(control, "_InitVisualization")
        self.assertIn("_VisPixels($g_iVisWidth)", init, "the window counts in pixels")
        self.assertIn("_GDIPlus_MatrixScale($g_hVisScaleMatrix, $g_fVisFactor, $g_fVisFactor)", init)
        self.assertIn("_GDIPlus_GraphicsSetTransform($g_hBackBuffer, $g_hVisScaleMatrix)", init,
                      "the drawing stays in units of the layout")
        for name in ("_OnVisualizerClick", "_OnVisualizerMouseMove"):
            handler = body(control, name)
            self.assertIn("_VisUnits($iX)", handler, name)
            self.assertIn("_VisUnits($iY)", handler, name)

    def test_texts_are_drawn_in_pixels_of_the_image(self):
        # The world transform scaled the layout, and the font came out of the
        # graphics in points on top of that: at 200 % a text was twice the
        # size of the box the layout had planned for it.
        draw = read_source(DRAW)
        texts = body(draw, "_DrawVisualizerText")
        self.assertTrue(texts, "every text goes through _DrawVisualizerText")
        self.assertNotIn("_GDIPlus_GraphicsDrawStringEx(", draw.replace(texts, ""),
                         "a text drawn anywhere else is scaled twice")
        self.assertIn("_CreateVisualizerFont($iSize * $g_fVisFactor, $iStyle)", texts,
                      "the font carries the display scaling")
        self.assertLess(texts.index("_GDIPlus_GraphicsSetTransform($g_hBackBuffer, $g_hVisIdentityMatrix)"),
                        texts.index("_GDIPlus_GraphicsDrawStringEx("),
                        "a text is drawn without the world transform")
        self.assertIn("_GDIPlus_GraphicsSetTransform($g_hBackBuffer, $g_hVisScaleMatrix)", texts,
                      "the transform of the layout comes back after the text")

    def test_visualizer_paints_itself_again(self):
        # The image reached the window only by drawing it onto the device
        # context of the window. Asked for a redraw - uncovered, or captured
        # with WM_PRINT - the window showed nothing but the grey of Windows.
        control = read_source(VISUALIZER)
        self.assertIn('GUIRegisterMsg($WM_ERASEBKGND, "_OnVisualizerEraseBkgnd")', control)
        erase = body(control, "_OnVisualizerEraseBkgnd")
        self.assertTrue(erase, "the window needs the handler for WM_ERASEBKGND")
        self.assertIn("_GDIPlus_GraphicsDrawImage($hGraphic, $g_hPresentBitmap, 0, 0)", erase,
                      "the handler draws the last complete frame into the device context of the message")
        self.assertTrue(erase.rstrip().endswith("Return 1\nEndFunc"),
                        "the handler reports that it erased the background")

    def test_repaint_shows_a_complete_frame(self):
        # An image of the compiled app in a gate showed a frame half drawn:
        # title and monitors, no marker, no legend, no info button. A request
        # to draw had reached the handler while a frame was being drawn, and
        # the handler drew the back buffer. The frame now ends by copying the
        # back buffer into a second image, and only that one is shown.
        control = read_source(VISUALIZER)
        init = body(control, "_InitVisualization")
        self.assertIn("$g_hPresentBitmap = _GDIPlus_BitmapCreateFromGraphics($iWindowWidth, $iWindowHeight, $g_hGraphics)",
                      init, "the shown image has the size of the image of the window")
        erase = body(control, "_OnVisualizerEraseBkgnd")
        self.assertIn("_GDIPlus_GraphicsDrawImage($hGraphic, $g_hPresentBitmap, 0, 0)", erase,
                      "the handler shows the last complete frame")
        draw = body(read_source(DRAW), "_DrawVisualization")
        self.assertIn("_GDIPlus_GraphicsDrawImage($g_hPresentGraphics, $g_hBitmap, 0, 0)", draw,
                      "the frame ends by copying the back buffer into the shown image")
        self.assertLess(draw.index("_GDIPlus_GraphicsDrawImage($g_hPresentGraphics, $g_hBitmap, 0, 0)"),
                        draw.index("_GDIPlus_GraphicsDrawImage($g_hGraphics, $g_hPresentBitmap, 0, 0)"),
                        "the shown image is complete before the window gets it")
        self.assertNotIn("_GDIPlus_GraphicsDrawImage($g_hGraphics, $g_hBitmap, 0, 0)", control + draw,
                         "the window never gets the back buffer straight")
        self.assertIn("$g_hPresentBitmap = 0", body(control, "_CloseVisualization"),
                      "the shown image is released with the rest")

    def test_number_yields_to_the_marker(self):
        # The number sat in the middle of the monitor, under the translucent
        # marker of a centred window, and stuck out around it.
        draw = read_source(DRAW)
        self.assertNotIn("_GDIPlus_StringFormatSetLineAlign(", body(draw, "_DrawMonitorNumber"))
        monitors = body(draw, "_DrawMonitors")
        clip = monitors.index("_GDIPlus_GraphicsSetClipRect(")
        number = monitors.index("_DrawMonitorNumber(")
        reset = monitors.index("_GDIPlus_GraphicsResetClip(")
        self.assertLess(clip, number)
        self.assertLess(number, reset)

    def test_shadows_before_monitors(self):
        # A shadow reaches two pixels past its monitor. Drawn monitor by
        # monitor it lay over the neighbour that was drawn before it.
        draw_monitors = body(read_source(DRAW), "_DrawMonitors")
        shadow = draw_monitors.index("$COLOR_WIN11_SHADOW")
        first_monitor = draw_monitors.index("_DrawRoundedRectangle(")
        self.assertIn("Next", draw_monitors[shadow:first_monitor],
                      "the loop over the shadows ends before a monitor is drawn")

    def test_info_dialog_shows_the_geometry_of_the_slider(self):
        # It announced a "connection line" the map never drew.
        text = read_source(VISUALIZER)
        self.assertNotIn("Verbindungslinie", text)
        self.assertTrue(body(text, "_ShowVisualizerInfo"))
        self.assertNotIn("_GetMonitors(", body(text, "_ShowVisualizerInfo"),
                         "the dialog must show the layout the slider works with")

    def test_visualizer_does_not_detect_monitors_itself(self):
        self.assertNotIn("_GetMonitors(", body(read_source(VISUALIZER),
                                               "_UpdateVisualization"))

    def test_click_brings_the_window_to_the_monitor(self):
        # The click set the number of the monitor only, and the update that
        # followed read the monitor of the window back: the click never
        # changed anything.
        click = body(read_source(VISUALIZER), "_OnVisualizerClick")
        self.assertIn("_CenterOnMonitor($g_hMainGUI, $iClickedMonitor)", click,
                      "a click on a monitor brings the window there")
        self.assertLess(click.index("_CenterOnMonitor("), click.index("_UpdateVisualization()"),
                        "the window is there before the update reads its monitor")


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    suite.addTests(loader.loadTestsFromTestCase(VisualizerGuardTests))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
