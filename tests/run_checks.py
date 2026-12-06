#!/usr/bin/env python3
"""Runs every offline check for this project and returns a single exit code.

    python tests/run_checks.py

Steps:
  1. AU3Check (only if AutoIt is installed - optional, never required)
  2. static analyzer (encoding, includes, blocks, symbols, variables, DllCall,
     GDI+, and what Au3Check sees when it checks one file on its own)
  3. geometry / negative-coordinate tests
  4. reference model tests
  5. display environment tests (DPI awareness, layout changes)
  6. visual layout model tests (the map the visualizer draws)
  7. park / slide-in lifecycle (parked window stays parked, slide-in target)
  8. source guards (the AutoIt sources keep the guards the model relies on)
  9. visualizer guards (drawing, hit test and info dialog share one layout)
  10. analyzer self-tests (every rule fires on a synthetic violation)
  11. per-file rule self-tests (functions and globals in the include order
      of a single file)
  12. park / slide-in lifecycle and public API guard self-tests
  13. tray menu guard self-tests (OnEvent mode, exit item of the app)
  14. frame guard self-tests (the key of a frame names every input of the
      picture; the update draws only when the key changed)

Everything runs offline and is deterministic. Exit code 0 means all green.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "tests" / "tools"


def run(label: str, command: list[str]) -> bool:
    print()
    print("=" * 70)
    print(label)
    print("=" * 70)
    completed = subprocess.run(command, cwd=ROOT, check=False)
    print(f"-> exit code {completed.returncode}")
    return completed.returncode == 0


def find_au3check() -> str | None:
    for name in ("Au3Check.exe", "au3check.exe", "Au3Check"):
        found = shutil.which(name)
        if found:
            return found
    for base in (r"C:\Program Files (x86)\AutoIt3\Au3Check",
                 r"C:\Program Files\AutoIt3\Au3Check"):
        candidate = Path(base)
        if candidate.is_file():
            return str(candidate)
    return None


def main() -> int:
    results: list[tuple[str, bool]] = []

    au3check = find_au3check()
    if au3check:
        for entry in ("src/main.au3", "SliderSystem.au3"):
            results.append((
                f"AU3Check {entry}",
                run(f"AU3Check: {entry}", [au3check, entry])))
    else:
        print("AU3Check not installed - skipping compiler-level syntax check")
        print("(the static analyzer below covers structure, symbols and encoding)")

    results.append((
        "static analyzer",
        run("Static analyzer", [sys.executable, str(TOOLS / "au3_static_analyzer.py")])))

    results.append((
        "geometry tests",
        run("Geometry / negative-coordinate tests",
            [sys.executable, str(TOOLS / "test_geometry.py")])))

    results.append((
        "geometry model tests",
        run("Reference model tests",
            [sys.executable, str(TOOLS / "test_geometry_model.py")])))

    results.append((
        "display environment tests",
        run("Display environment tests",
            [sys.executable, str(TOOLS / "test_display_env.py")])))

    results.append((
        "visual layout model tests",
        run("Visual layout model tests",
            [sys.executable, str(TOOLS / "test_visual_layout_model.py")])))

    results.append((
        "slide lifecycle tests",
        run("Park / slide-in lifecycle tests",
            [sys.executable, str(TOOLS / "test_slide_lifecycle.py")])))

    results.append((
        "source guards",
        run("Source guards",
            [sys.executable, str(TOOLS / "test_source_guards.py")])))

    results.append((
        "visualizer guards",
        run("Source guards: visualizer",
            [sys.executable, str(TOOLS / "test_visualizer_guards.py")])))

    results.append((
        "analyzer self-tests",
        run("Analyzer self-tests",
            [sys.executable, str(TOOLS / "test_analyzer_rules.py")])))

    results.append((
        "per-file rule tests",
        run("Self-tests: what Au3Check sees in a single file",
            [sys.executable, str(TOOLS / "test_file_rules.py")])))

    results.append((
        "facade guards",
        run("Slide lifecycle / public API guard self-tests",
            [sys.executable, str(TOOLS / "test_facade_guards.py")])))

    results.append((
        "tray guard tests",
        run("Tray menu guard self-tests",
            [sys.executable, str(TOOLS / "test_tray_guard.py")])))

    results.append((
        "frame guard tests",
        run("Frame key guard self-tests",
            [sys.executable, str(TOOLS / "test_frame_rule.py")])))

    print()
    print("=" * 70)
    print("SUMMARY")
    print("=" * 70)
    for label, ok in results:
        print(f"  {'PASS' if ok else 'FAIL'}  {label}")

    failed = [label for label, ok in results if not ok]
    if failed:
        print(f"\n{len(failed)} check(s) failed")
        return 1
    print("\nAll checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
