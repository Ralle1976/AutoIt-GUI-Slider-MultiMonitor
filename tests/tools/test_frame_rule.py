#!/usr/bin/env python3
"""Guard for the key of a frame of the visualizer.

The visualizer draws a frame only when the key of the frame changed
(src/modules/VisualizationFrame.au3). That is right only while the key names
every input of the picture - and while the update takes the key before the
drawing, stores it after it, and the close forgets it.

FrameRuleTests fires the two rules on synthetic programs,
FrameSourceGuardTests asserts them for the real sources and pins what the
key is allowed to leave out.

Run:  python tests/tools/test_frame_rule.py
"""

from __future__ import annotations

import unittest
from pathlib import Path

from au3_parser import Au3File, Issue, load_files, strip_code
from au3_frame_rule import OUTSIDE_KEY, check_frame_key, check_frame_wiring

FRAME = "src/modules/VisualizationFrame.au3"
DRAWING = "src/modules/VisualizationDraw.au3"
CONTROL = "src/modules/Visualization.au3"

# A key that names the hovered monitor and what stands in %s
KEY = (
    'Global $g_sVisualFrameDrawn = ""\n'
    "Func _VisualFrameKey()\n"
    "    Return $g_iHoveredMonitor%s\n"
    "EndFunc\n")

WIRED = (
    "Func _UpdateVisualization()\n"
    "    Local $sFrame = _VisualFrameKey()\n"
    "    If $sFrame = $g_sVisualFrameDrawn Then Return\n"
    "    _DrawVisualization()\n"
    "    $g_sVisualFrameDrawn = $sFrame\n"
    "EndFunc\n")
CLOSED = (
    "Func _CloseVisualization()\n"
    '    $g_sVisualFrameDrawn = ""\n'
    "EndFunc\n")


def _sources(**sources: str) -> tuple[list[Au3File], dict[str, Au3File]]:
    files = [Au3File(path=Path(rel), rel=rel, raw=b"", text=source,
                     lines=source.splitlines(), code=strip_code(source))
             for rel, source in sources.items()]
    return files, {au3.rel: au3 for au3 in files}


def _key_findings(drawing: str, key: str = KEY % "") -> list[Issue]:
    files, by_rel = _sources(**{FRAME: key, DRAWING: drawing})
    return check_frame_key(files, by_rel)


def _wiring_findings(control: str) -> list[Issue]:
    files, by_rel = _sources(**{CONTROL: control})
    return check_frame_wiring(files, by_rel)


class FrameRuleTests(unittest.TestCase):
    def test_rule_names_an_input_the_key_lacks(self):
        findings = _key_findings(
            "Func _DrawVisualization()\n"
            "    _DrawMarker()\n"
            "EndFunc\n"
            "Func _DrawMarker()\n"
            "    Local $sText = $g_sMarkerText\n"
            "EndFunc\n")
        self.assertEqual([(f.code, f.path, f.line) for f in findings],
                         [("FRAME001", DRAWING, 5)])
        self.assertIn("$g_sMarkerText in _DrawMarker()", findings[0].message)

    def test_rule_accepts_an_input_the_key_names(self):
        drawing = "Func _DrawVisualization()\n    Local $sText = $g_sMarkerText\nEndFunc\n"
        self.assertEqual(_key_findings(drawing, KEY % " & $g_sMarkerText"), [])

    def test_rule_accepts_locals_and_constants(self):
        drawing = (
            "Func _DrawVisualization()\n"
            "    _DrawMarker($g_iHoveredMonitor, $VIS_MARGIN)\n"
            "EndFunc\n"
            "Func _DrawMarker($iMonitor, $iMargin)\n"
            "    Local $sText = $iMonitor & $iMargin\n"
            "EndFunc\n")
        self.assertEqual(_key_findings(drawing), [])

    def test_rule_accepts_what_the_key_may_leave_out(self):
        drawing = ("Func _DrawVisualization()\n"
                   "    _GDIPlus_GraphicsClear($g_hBackBuffer)\n"
                   "EndFunc\n")
        self.assertEqual(_key_findings(drawing), [])

    def test_rule_leaves_the_log_out(self):
        drawing = (
            "Func _DrawVisualization()\n"
            "    _LogInfo($g_iHoveredMonitor)\n"
            "EndFunc\n"
            "Func _LogInfo($iMonitor)\n"
            "    ConsoleWrite($g_sLogFilePath & $iMonitor)\n"
            "EndFunc\n")
        self.assertEqual(_key_findings(drawing), [])

    def test_rule_wants_the_window_read_of_the_drawing_in_the_key(self):
        drawing = ("Func _DrawVisualization()\n"
                   "    Local $iState = WinGetState($g_hMainGUI)\n"
                   "EndFunc\n")
        findings = _key_findings(drawing, KEY % " & IsHWnd($g_hMainGUI)")
        self.assertEqual([(f.code, f.line) for f in findings], [("FRAME001", 2)])
        self.assertIn("WinGetState() in _DrawVisualization()", findings[0].message)

    def test_rule_accepts_the_window_read_the_key_uses(self):
        drawing = ("Func _DrawVisualization()\n"
                   "    Local $iState = WinGetState($g_hMainGUI)\n"
                   "EndFunc\n")
        self.assertEqual(_key_findings(drawing, KEY % " & WinGetState($g_hMainGUI)"), [])

    def test_rule_leaves_a_program_without_the_drawing_alone(self):
        files, by_rel = _sources(**{FRAME: KEY % ""})
        self.assertEqual(check_frame_key(files, by_rel), [])
        self.assertEqual(check_frame_wiring(files, by_rel), [])

    def test_rule_accepts_the_wiring(self):
        self.assertEqual(_wiring_findings(WIRED + CLOSED), [])

    def test_rule_spells_the_update_and_the_close(self):
        every_time = WIRED.replace("Func _UpdateVisualization", "Func _updatevisualization").replace(
            "    If $sFrame = $g_sVisualFrameDrawn Then Return\n", "")
        keeps = "Func _closevisualization()\n    GUIDelete($g_hVisualizerGUI)\nEndFunc\n"
        findings = _wiring_findings(every_time + keeps)
        self.assertEqual([f.code for f in findings], ["FRAME002", "FRAME002"])
        self.assertIn("_updatevisualization()", findings[0].message)
        self.assertIn("_closevisualization()", findings[1].message)

    def test_rule_flags_an_update_that_draws_every_time(self):
        without_compare = WIRED.replace("    If $sFrame = $g_sVisualFrameDrawn Then Return\n", "")
        findings = _wiring_findings(without_compare + CLOSED)
        self.assertEqual([(f.code, f.line) for f in findings], [("FRAME002", 1)])

    def test_rule_flags_a_key_stored_before_the_drawing(self):
        stored_first = (
            "Func _UpdateVisualization()\n"
            "    Local $sFrame = _VisualFrameKey()\n"
            "    If $sFrame = $g_sVisualFrameDrawn Then Return\n"
            "    $g_sVisualFrameDrawn = $sFrame\n"
            "    _DrawVisualization()\n"
            "EndFunc\n")
        self.assertEqual([f.code for f in _wiring_findings(stored_first + CLOSED)], ["FRAME002"])

    def test_rule_flags_work_between_the_key_and_the_drawing(self):
        with_work = WIRED.replace("    _DrawVisualization()\n",
                                  "    _MoveWindow()\n    _DrawVisualization()\n")
        self.assertEqual([f.code for f in _wiring_findings(with_work + CLOSED)], ["FRAME002"])

    def test_rule_flags_a_key_taken_with_an_argument(self):
        with_argument = WIRED.replace("Local $sFrame = _VisualFrameKey()", "Local $sFrame = _VisualFrameKey($aPos)")
        self.assertEqual([f.code for f in _wiring_findings(with_argument + CLOSED)], ["FRAME002"])

    def test_rule_flags_a_close_that_keeps_the_key(self):
        keeps = "Func _CloseVisualization()\n    GUIDelete($g_hVisualizerGUI)\nEndFunc\n"
        self.assertEqual([(f.code, f.line) for f in _wiring_findings(WIRED + keeps)], [("FRAME002", 7)])

    def test_rule_reads_the_forgotten_key_from_code_not_from_a_comment(self):
        commented = CLOSED.replace('    $g_sVisualFrameDrawn = ""\n',
                                   '    ; $g_sVisualFrameDrawn = "" is history\n')
        self.assertEqual([f.code for f in _wiring_findings(WIRED + commented)], ["FRAME002"])


class FrameSourceGuardTests(unittest.TestCase):
    def test_the_key_names_every_input_of_the_picture(self):
        files, _load_issues, by_rel = load_files()
        self.assertEqual([issue.render() for issue in check_frame_key(files, by_rel)], [])

    def test_the_update_and_the_close_keep_the_key_in_step(self):
        files, _load_issues, by_rel = load_files()
        self.assertEqual([issue.render() for issue in check_frame_wiring(files, by_rel)], [])

    def test_the_key_leaves_out_only_what_it_leaves_out_today(self):
        # OUTSIDE_KEY is the way to silence the rule. An entry there is a
        # statement about the drawing, so a new one has to be made here too
        self.assertEqual(set(OUTSIDE_KEY), {
            "g_hvisualizergui", "g_hbackbuffer", "g_hbitmap", "g_hgraphics",
            "g_hpresentbitmap", "g_hpresentgraphics", "g_hvisscalematrix",
            "g_hvisidentitymatrix", "g_hfontfamilyui", "__g_hgdipdll",
            "g_fscale", "g_imonitorcount"})


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    suite.addTests(loader.loadTestsFromTestCase(FrameRuleTests))
    suite.addTests(loader.loadTestsFromTestCase(FrameSourceGuardTests))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
