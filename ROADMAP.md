# Roadmap

## Current Scope

- Multi-monitor GUI slider system for AutoIt3 with 4 slider modes (`Standard`, `Classic`, `Direct`, `Continuous`)
- Park lifecycle: a slid-out window stays parked and slides back in to where it came from (`SlideGeometry.au3`, `SliderLogic.au3`)
- Monitor layout detection, Windows 11 style visualizer, and auto-slide logic (`src/modules/`)
- One public `_SliderSystem_*` API in `src/modules/SliderSystem.au3`; `SliderSystem.au3` at the root is its include path
- Diagnostic and end-to-end test scripts (`tests/`), reference models and source guards (`tests/tools/`)
- Milestone specification and audit in [docs/SPEC_WALL.md](docs/SPEC_WALL.md), manual acceptance in [docs/ACCEPTANCE_TESTS.md](docs/ACCEPTANCE_TESTS.md)

## Near-Term Priorities

- Public-main consolidation: the Windows gate is green on the consolidated stand; manual acceptance tests A1 to A11 and the sign-off of the behaviour changes in `docs/SPEC_WALL.md` are open
- Visualizer: draw the monitors at their real positions - today they are placed in one gapless row that keeps only the vertical offset (A10 in `docs/SPEC_WALL.md`)
- Split the four files over the 500-line budget: `GUIControl.au3`, `MonitorDetection.au3`, `AutoSlideMode.au3`, `examples/simple-example-onevent.au3`
- Resolve the second configuration system: `src/includes/Settings.au3` is not included anywhere and reads other sections than `ConfigManager.au3` and the example INI
- Remove the dead code `_CorrectMonitorPositions()` in `MonitorDetection.au3`

## Done

- Park lifecycle: park and slide-in targets moved to pure coordinate math in
  `SlideGeometry.au3`, the lost-window rule is park-aware, minimized windows
  are skipped by the recovery, the slide-in returns to the position before
  the slide-out
- Public API consolidated into one implementation with `_SliderSystem_SlideIn()`;
  requests before init or during an animation are rejected with `@error`,
  an unknown mode name changes nothing; the README lists exactly the
  implemented functions
- End-to-end AutoIt tests for the geometry, the real window lifecycle and the
  public API run in the Windows gate; the reference model and the source
  guards cover the same rules offline
- Mixed-DPI hardening: the process declares its DPI awareness (`DpiAwareness.au3`),
  the monitor rectangles are converted into the coordinate space of the window
  APIs, and the per-monitor DPI is read from the API - the visualizer scales
  the labels only and draws every monitor by one common factor; guarded by the
  analyzer rule `DLL001`, the source guards, the reference model and
  `tests/test_dpi_scaling.au3` (red on the sources before the fix, green after)
- DPI fallback crash fixed: the scaling no longer reads a row behind the end of
  the details array (found by the Windows gate, invisible to the offline suite)
- The self-tests of the analyzer rules moved from the source guards into
  `tests/tools/test_analyzer_rules.py`; both files stay under 300 lines
- Runtime monitor changes: a monitor that is plugged in, unplugged or
  rearranged is detected (`MonitorChange.au3`), the active monitor is
  re-assigned and the visualizer is refreshed
- Negative virtual-screen layouts and the DEVMODEW struct are covered by the
  offline reference model and the static analyzer

## Maintenance & Quality

- Automated zero-leak repository hygiene checks in CI
- Keep examples and architecture notes consistent with module interfaces
- Keep `docs/SPEC_WALL.md` and `docs/ACCEPTANCE_TESTS.md` in step with every wave

## Non-Goals

- Cross-platform ports outside Windows and AutoIt3
