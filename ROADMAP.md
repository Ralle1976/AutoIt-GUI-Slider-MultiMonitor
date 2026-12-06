# Roadmap

## Current Scope

- Multi-monitor GUI slider system for AutoIt3 with 4 slider modes (`Standard`, `Classic`, `Direct`, `Continuous`)
- Park lifecycle: a slid-out window stays parked and slides back in to where it came from (`SlideGeometry.au3`, `SliderLogic.au3`)
- Monitor layout detection, Windows 11 style visualizer, and auto-slide logic (`src/modules/`)
- One public `_SliderSystem_*` API in `src/modules/SliderSystem.au3`; `SliderSystem.au3` at the root is its include path
- Diagnostic and end-to-end test scripts (`tests/`), reference models and source guards (`tests/tools/`)
- Milestone specification and audit in [docs/SPEC_WALL.md](docs/SPEC_WALL.md), manual acceptance in [docs/ACCEPTANCE_TESTS.md](docs/ACCEPTANCE_TESTS.md)

## Near-Term Priorities

- Public-main consolidation: the gate as a job is green on the consolidated stand (`scripts/gate_job.ps1`: complete gate, proof rendered and live, smoke of both builds, nine red runs); manual acceptance tests A1 to A11 and the sign-off of the behaviour changes in `docs/SPEC_WALL.md` are open
- The smoke of the compiled app does not measure the texts of the app's windows; only the live proof does, in its own process
- Split the four files over the 500-line budget: `GUIControl.au3`, `MonitorDetection.au3`, `AutoSlideMode.au3`, `examples/simple-example-onevent.au3`
- Remove the dead code `_CorrectMonitorPositions()` in `MonitorDetection.au3`

## Done

- Windows follow the monitor they stand on: the main window and the
  configuration dialog grow with the display scaling of that monitor (its
  DPI), and their fonts are created with it - AutoIt computes a font in
  points from the screen of the process, so the text stayed 193x24 pixel on
  every monitor of the gate machine (100 %, 150 %, 200 %) and the palette
  was half as big as it should be on the scaled ones. The live proof
  measures the main window on a monitor with another scaling: its size, the
  size of its title and the fit of its texts
- The second configuration system is gone: `src/includes/Settings.au3` was
  included by nobody and promised INI sections (`AutoSlide/...`,
  `Visualizer/Enabled`) that nothing read. `ConfigManager.au3` and the
  example INI are the contract
- Windows follow the monitor they stand on: the main window and the
  configuration dialog grow with the display scaling of that monitor (its
  DPI), and their fonts are created with it - AutoIt computes a font in
  points from the screen of the process, so the text stayed 193x24 pixel on
  every monitor of the gate machine (100 %, 150 %, 200 %) and the palette
  was half as big as it should be on the scaled ones. The live proof
  measures the main window on a monitor with another scaling: its size, the
  size of its title and the fit of its texts
- The second configuration system is gone: `src/includes/Settings.au3` was
  included by nobody and promised INI sections (`AutoSlide/...`,
  `Visualizer/Enabled`) that nothing read. `ConfigManager.au3` and the
  example INI are the contract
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
- Visualizer draws the monitors as Windows arranges them (A10): gaps and
  stacked rows stay, one factor for all, the map lies centred; a click on a
  monitor brings the window to that monitor, and the main window numbers the
  monitors like the map does
- Visualizer at rest: `_UpdateVisualization()` draws only when the key of the
  frame changed (`VisualizationFrame.au3`). The compiled app went from 5 to 7
  per cent of one core to 0 to 0.3 per cent in three runs that did not record
  the cursor of the machine; while the cursor moved over the desk the smoke
  measured 0.5 to 2.5 per cent. The analyzer rules `FRAME001` and `FRAME002`
  keep the key complete
- A frame is never shown half drawn: the window is repainted from a copy of
  the last whole frame
- The visual proof (`tests/capture_proof.au3`): ten desk layouts rendered
  from synthetic data, three of them again at 200 %, and a live run on the
  real desk with the windows of the app
- The gate as a job (`scripts/gate_job.ps1`) with nine red runs: a change
  that has to turn the proof or the smoke red
  ([docs/QUALITY_GATE.md](docs/QUALITY_GATE.md))
- Analyzer rules for a file that is checked on its own (`SYM004`, `VAR002`)

## Maintenance & Quality

- Automated zero-leak repository hygiene checks in CI
- Keep examples and architecture notes consistent with module interfaces
- Keep `docs/SPEC_WALL.md` and `docs/ACCEPTANCE_TESTS.md` in step with every wave

## Non-Goals

- Cross-platform ports outside Windows and AutoIt3
