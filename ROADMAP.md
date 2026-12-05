# Roadmap

## Current Scope

- Multi-monitor GUI slider system for AutoIt3 with 4 slider modes (`Standard`, `Classic`, `Direct`, `Continuous`)
- Monitor layout detection, Windows 11 style visualizer, and auto-slide logic (`src/modules/`)
- Simplified `SliderSystem.au3` wrapper and diagnostic test scripts (`tests/`)

## Near-Term Priorities

- Keep `src/config/settings.ini.example` and diagnostic scripts in `tests/` synchronized with `src/modules/`
- Extend the offline check suite with a rule set for the DEVMODEW struct and the coordinate spaces

## Done

- Mixed-DPI hardening: the process declares its DPI awareness (`DpiAwareness.au3`),
  the monitor rectangles are converted into the coordinate space of the window
  APIs, and the per-monitor DPI is read instead of guessed
- Runtime monitor changes: a monitor that is plugged in, unplugged or
  rearranged is detected (`MonitorChange.au3`), the active monitor is
  re-assigned and the visualizer is refreshed
- Negative virtual-screen layouts and the DEVMODEW struct are covered by the
  offline reference model and the static analyzer

## Maintenance & Quality

- Automated zero-leak repository hygiene checks in CI
- Keep examples and architecture notes consistent with module interfaces

## Non-Goals

- Cross-platform ports outside Windows and AutoIt3
