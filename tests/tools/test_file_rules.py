#!/usr/bin/env python3
"""Self-tests of the per-file analyzer rules: what Au3Check sees when it
checks one file on its own.

Every rule has to fire on the shapes that failed on the machine with AutoIt
and stay silent on the corrected shape.

Run:  python tests/tools/test_file_rules.py
"""

from __future__ import annotations

import unittest
from pathlib import Path

from au3_file_rules import check_declaration_order, check_file_symbols
from au3_parser import ROOT, Au3File, build_programs, strip_code
from au3_symbol_rules import check_symbols


def build(rel: str, source: str) -> Au3File:
    raw = b"\xef\xbb\xbf" + source.encode("utf-8")
    return Au3File(path=ROOT / rel, rel=rel, raw=raw, text=source,
                   lines=source.splitlines(), code=strip_code(source))


def sources(**texts: str) -> tuple[list[Au3File], dict[str, Au3File]]:
    files = [build(rel, text) for rel, text in texts.items()]
    return files, {au3.rel: au3 for au3 in files}


def spots(findings: list) -> list[tuple[str, str, int]]:
    return [(issue.code, issue.path, issue.line) for issue in findings]


LOGIC = '#include-once\nFunc _Center($h)\n    Return True\nEndFunc\n'
WINDOW_WITHOUT = '#include-once\nFunc _On()\n    _Center($h)\nEndFunc\n'
WINDOW_WITH = '#include-once\n#include "Logic.au3"\n' + WINDOW_WITHOUT[len("#include-once\n"):]
APP = '#include "Logic.au3"\n#include "Window.au3"\n'

HANDLER = '#include-once\nFunc _OnClose()\nEndFunc\n'
WIRED = '#include-once\nGUISetOnEvent($GUI_EVENT_CLOSE, "_OnClose", $h)\n'


class FileRuleTests(unittest.TestCase):

    def test_a_function_needs_its_module_in_the_same_file(self):
        files, by_rel = sources(**{"Logic.au3": LOGIC, "Window.au3": WINDOW_WITHOUT})
        self.assertEqual(spots(check_file_symbols(files, by_rel)),
                         [("SYM004", "Window.au3", 3)])

    def test_the_module_included_the_function_is_defined(self):
        files, by_rel = sources(**{"Logic.au3": LOGIC, "Window.au3": WINDOW_WITH})
        self.assertEqual(check_file_symbols(files, by_rel), [])

    def test_a_complete_program_does_not_hide_the_incomplete_file(self):
        # The rule per program is satisfied - the app brings both modules
        # together - and Au3Check still fails on Window.au3 alone.
        files, by_rel = sources(**{"Logic.au3": LOGIC, "Window.au3": WINDOW_WITHOUT,
                                   "App.au3": APP})
        programs = build_programs(files, by_rel)
        self.assertFalse([issue for issue in check_symbols(programs, by_rel)
                          if issue.code == "SYM002"])
        self.assertEqual(spots(check_file_symbols(files, by_rel)),
                         [("SYM004", "Window.au3", 3)])

    def test_a_handler_named_as_a_string_needs_its_module(self):
        files, by_rel = sources(**{"Handlers.au3": HANDLER, "Main.au3": WIRED})
        self.assertEqual(spots(check_file_symbols(files, by_rel)),
                         [("SYM004", "Main.au3", 2)])

    def test_a_handler_whose_module_is_included(self):
        main = '#include "Handlers.au3"\n' + WIRED
        files, by_rel = sources(**{"Handlers.au3": HANDLER, "Main.au3": main})
        self.assertEqual(check_file_symbols(files, by_rel), [])

    def test_a_global_declared_behind_the_include_of_its_user(self):
        # The shape of $g_fVisFactor: the control declares the global below
        # the include of the drawing, which uses it in its functions.
        files, by_rel = sources(**{
            "Control.au3": '#include-once\n#include "Draw.au3"\nGlobal $g_Scale = 0\n',
            "Draw.au3": '#include-once\nFunc _Draw()\n    Return Int($g_Scale)\nEndFunc\n',
            "App.au3": '#include "Control.au3"\n',
        })
        self.assertEqual(spots(check_declaration_order(files, by_rel)),
                         [("VAR002", "Draw.au3", 3)])

    def test_the_global_declared_in_a_module_the_user_includes(self):
        files, by_rel = sources(**{
            "Layout.au3": '#include-once\nGlobal $g_Scale = 0\n',
            "Control.au3": '#include-once\n#include "Layout.au3"\n#include "Draw.au3"\n',
            "Draw.au3": '#include-once\n#include "Layout.au3"\n'
                        'Func _Draw()\n    Return Int($g_Scale)\nEndFunc\n',
            "App.au3": '#include "Control.au3"\n',
        })
        self.assertEqual(check_declaration_order(files, by_rel), [])

    def test_a_name_an_initializer_uses_is_not_a_local(self):
        # Local $hFont = _Make($g_Scale) declares one variable; the second
        # is a use of the global, and that one stands behind the function.
        files, by_rel = sources(**{
            "Control.au3": '#include-once\n#include "Draw.au3"\nGlobal $g_Scale = 0\n',
            "Draw.au3": '#include-once\nFunc _Draw()\n'
                        '    Local $hFont = _Make($g_Scale)\n    Return $hFont\nEndFunc\n',
        })
        self.assertEqual(spots(check_declaration_order(files, by_rel)),
                         [("VAR002", "Draw.au3", 3)])

    def test_locals_constants_and_declared_globals_pass(self):
        files, by_rel = sources(**{
            "Vars.au3": '#include-once\nGlobal Const $K_MARGIN = 40\nGlobal $g_Scale = 1\n',
            "Draw.au3": '#include-once\n#include "Vars.au3"\n'
                        'Func _Draw($iX, ByRef $iW)\n'
                        '    Local $aSize[2] = [$iX * $g_Scale, $K_MARGIN]\n'
                        '    For $i = 0 To 1\n'
                        '        $iW += $aSize[$i]\n'
                        '    Next\n'
                        '    Global $g_Scale = 2\n'
                        '    Return $iW\n'
                        'EndFunc\n',
            "App.au3": '#include "Draw.au3"\nLocal $iTotal = _Draw(1, 0)\n',
        })
        self.assertEqual(check_declaration_order(files, by_rel), [])


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    suite.addTests(loader.loadTestsFromTestCase(FileRuleTests))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
