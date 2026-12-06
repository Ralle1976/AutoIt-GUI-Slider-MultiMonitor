#!/usr/bin/env python3
"""Guard for the wiring of the tray menu.

TrayItemSetOnEvent() only stores a handler: AutoIt calls it while
TrayOnEventMode is 1. The app dropped its TrayGetMsg() loop in v2.0 and
never switched the mode - from then on every tray item was dead, including
"Beenden", and the main window has no close button.

TrayRuleTests fires the analyzer rule on synthetic programs,
TraySourceGuardTests asserts the wiring of the real sources.

Run:  python tests/tools/test_tray_guard.py
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

from au3_parser import Au3File, Issue, build_programs, load_files, strip_code
from au3_tray_rule import check_tray_menu

ROOT = Path(__file__).resolve().parents[2]
MAIN = ROOT / "src/main.au3"
EXAMPLE = ROOT / "examples/simple-example-onevent.au3"

ITEM = 'Local $id = TrayCreateItem("Beenden")\n'
HANDLER = 'TrayItemSetOnEvent($id, "_Exit")\n'


class TrayRuleTests(unittest.TestCase):
    @staticmethod
    def _findings(entry: str, closure: list[str], **sources: str) -> list[Issue]:
        by_rel = {}
        for rel, source in sources.items():
            by_rel[rel] = Au3File(path=Path(rel), rel=rel, raw=b"", text=source,
                                  lines=source.splitlines(), code=strip_code(source))
        return check_tray_menu({entry: closure}, by_rel)

    def test_rule_flags_handlers_without_the_event_mode(self):
        findings = self._findings("main.au3", ["main.au3"], **{
            "main.au3": 'Opt("TrayMenuMode", 3)\n' + ITEM + HANDLER})
        self.assertEqual([(f.code, f.path, f.line) for f in findings],
                         [("TRAY001", "main.au3", 3)])
        self.assertIn("TrayOnEventMode", findings[0].message)

    def test_rule_flags_items_nobody_reads(self):
        findings = self._findings("main.au3", ["main.au3"], **{"main.au3": ITEM})
        self.assertEqual([(f.code, f.line) for f in findings], [("TRAY001", 1)])

    def test_rule_accepts_the_event_mode(self):
        source = 'Opt("TrayOnEventMode", 1)\n' + ITEM + HANDLER
        self.assertEqual(self._findings("main.au3", ["main.au3"], **{"main.au3": source}), [])

    def test_rule_accepts_autoitsetoption_with_true(self):
        source = 'AutoItSetOption("TrayOnEventMode", True)\n' + ITEM + HANDLER
        self.assertEqual(self._findings("main.au3", ["main.au3"], **{"main.au3": source}), [])

    def test_rule_accepts_a_polled_menu(self):
        source = ITEM + 'Local $msg = TrayGetMsg()\n'
        self.assertEqual(self._findings("main.au3", ["main.au3"], **{"main.au3": source}), [])

    def test_rule_reads_the_option_from_an_included_module(self):
        findings = self._findings(
            "main.au3", ["main.au3", "opts.au3"],
            **{"main.au3": HANDLER,
               "opts.au3": '#include-once\nOpt("TrayOnEventMode", 1)\n'})
        self.assertEqual(findings, [])

    def test_rule_ignores_a_commented_out_option(self):
        source = '; Opt("TrayOnEventMode", 1)\n' + ITEM + HANDLER
        findings = self._findings("main.au3", ["main.au3"], **{"main.au3": source})
        self.assertEqual([f.code for f in findings], ["TRAY001"])

    def test_rule_ignores_the_option_in_a_comment(self):
        source = ('Opt("TrayMenuMode", 3)   ; Opt("TrayOnEventMode", 1) is history\n'
                  + ITEM + HANDLER)
        findings = self._findings("main.au3", ["main.au3"], **{"main.au3": source})
        self.assertEqual([f.code for f in findings], ["TRAY001"])

    def test_rule_flags_a_switched_off_event_mode(self):
        source = 'Opt("TrayOnEventMode", 0)\n' + ITEM + HANDLER
        findings = self._findings("main.au3", ["main.au3"], **{"main.au3": source})
        self.assertEqual([f.code for f in findings], ["TRAY001"])

    def test_rule_leaves_a_program_without_tray_items_alone(self):
        source = 'Opt("GUIOnEventMode", 1)\nGUICreate("x")\n'
        self.assertEqual(self._findings("main.au3", ["main.au3"], **{"main.au3": source}), [])


class TraySourceGuardTests(unittest.TestCase):
    def test_no_program_has_a_dead_tray_menu(self):
        files, _load_issues, by_rel = load_files()
        findings = check_tray_menu(build_programs(files, by_rel), by_rel)
        self.assertEqual([issue.render() for issue in findings], [])

    def test_the_app_and_its_example_set_the_event_mode(self):
        for path in (MAIN, EXAMPLE):
            with self.subTest(script=path.name):
                text = path.read_text(encoding="utf-8-sig")
                self.assertTrue(re.search(r'Opt\("TrayOnEventMode",\s*1\)', text),
                                f"{path.name} does not switch the tray to OnEvent mode")

    def test_the_exit_item_ends_the_app_like_the_close_of_the_window(self):
        text = MAIN.read_text(encoding="utf-8-sig")
        exit_item = re.search(r'TrayItemSetOnEvent\((\$\w+),\s*"_TrayExit"\)', text)
        self.assertIsNotNone(exit_item, "the tray needs an item that ends the app")
        self.assertRegex(text, r"Local " + re.escape(exit_item.group(1))
                         + r' = TrayCreateItem\("Beenden"\)')
        self.assertRegex(text, r"Func _TrayExit\(\)\s+_OnClose\(\)\s+EndFunc")


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    suite.addTests(loader.loadTestsFromTestCase(TrayRuleTests))
    suite.addTests(loader.loadTestsFromTestCase(TraySourceGuardTests))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
