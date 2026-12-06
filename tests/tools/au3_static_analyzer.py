#!/usr/bin/env python3
"""Deterministic offline static analyzer for the AutoIt3 sources.

Runs completely offline (no network, no AutoIt installation required) and
checks what actually breaks this project:

* encoding      - AutoIt reads files without a UTF-8 BOM as ANSI, which turns
                  umlauts and box-drawing characters into mojibake
* includes      - every relative #include must resolve, every included module
                  must be guarded by #include-once, no module may be included
                  twice within the same file
* blocks        - Func/If/While/For/Switch/With must be balanced
* symbols       - per program (resolved include graph): no duplicate functions,
                  no calls to helpers that are never defined
* single file   - what Au3Check sees when it checks one file on its own: no
                  function of the repository without its module included, no
                  global used before its declaration in the reading order
* variables     - no reads of variables that are never declared in that program
* short-circuit - AutoIt does not short-circuit And/Or, so array indexing must
                  never be combined with IsArray()/@error in one condition
* dllcall       - by-reference DllCall parameters must be variables
* gdi           - every GDI+ object created in a function is disposed there
* regressions   - guards for the bugs fixed in this hardening pass
* slide cycle   - park / slide-in lifecycle, single public _SliderSystem_* API
* display env   - DPI awareness and runtime monitor layout changes
* tray menu     - every tray item must reach its handler (OnEvent mode)
* frame         - the key of a frame names every input of the picture, and
                  the update draws only when the key changed
* hygiene       - no build artifacts, secrets, local user paths or PII

Exit code 0 means every ERROR-level check passed.

Parsing lives in au3_parser.py, the rules in au3_rules.py, the geometry model
in geometry_model.py.
"""

from __future__ import annotations

import sys

from au3_parser import build_programs, load_files
from au3_file_rules import check_declaration_order, check_file_symbols
from au3_frame_rule import check_frame_key, check_frame_wiring
from au3_rules import (
    check_blocks, check_devinfo, check_dllcall_byref, check_duplicate_includes,
    check_encoding, check_file_sizes, check_gdi_balance,
    check_hygiene, check_includes, check_short_circuit,
)
from au3_slide_rules import check_public_api, check_slide_lifecycle
from au3_source_guards import (
    check_dpi_awareness, check_monitor_change, check_regressions,
)
from au3_symbol_rules import check_symbols, check_variables
from au3_tray_rule import check_tray_menu


def main() -> int:
    files, issues, by_rel = load_files()
    if not files:
        print("no .au3 files found - wrong working directory?")
        return 1

    programs = build_programs(files, by_rel)

    issues += check_encoding(files)
    issues += check_includes(files, by_rel)
    issues += check_duplicate_includes(files)
    for au3 in files:
        issues += check_blocks(au3)
    issues += check_symbols(programs, by_rel)
    issues += check_file_symbols(files, by_rel)
    issues += check_declaration_order(files, by_rel)
    issues += check_variables(programs, by_rel)
    issues += check_short_circuit(files)
    issues += check_dllcall_byref(files)
    issues += check_gdi_balance(files)
    issues += check_devinfo(files, by_rel)
    issues += check_regressions(files, by_rel)
    issues += check_slide_lifecycle(files, by_rel)
    issues += check_public_api(files, by_rel)
    issues += check_dpi_awareness(files, by_rel)
    issues += check_monitor_change(files, by_rel)
    issues += check_tray_menu(programs, by_rel)
    issues += check_frame_key(files, by_rel)
    issues += check_frame_wiring(files, by_rel)
    issues += check_hygiene(files)
    issues += check_file_sizes(files)

    errors = [issue for issue in issues if issue.level == "ERROR"]
    warnings = [issue for issue in issues if issue.level == "WARN"]

    for issue in errors + warnings:
        print(issue.render())

    print()
    print(f"analyzed {len(files)} AutoIt files in {len(programs)} programs")
    print(f"errors: {len(errors)}  warnings: {len(warnings)}")
    if errors:
        print("RESULT: FAIL")
        return 1
    print("RESULT: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
