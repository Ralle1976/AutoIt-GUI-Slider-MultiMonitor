# Roadmap

## Current Scope

- Multi-monitor GUI slider system for AutoIt3 with 4 slider modes (`Standard`, `Classic`, `Direct`, `Continuous`)
- Monitor layout detection, Windows 11 style visualizer, and auto-slide logic (`src/modules/`)
- Simplified `SliderSystem.au3` wrapper and diagnostic test scripts (`tests/`)

## Near-Term Priorities

- Harden coordinate calculations for mixed-DPI and negative virtual-screen layouts on Windows 10/11
- Keep `src/config/settings.ini.example` and diagnostic scripts in `tests/` synchronized with `src/modules/`
- Resolve edge cases when monitors are connected or rearranged at runtime

## Maintenance & Quality

- Automated zero-leak repository hygiene checks in CI
- Keep examples and architecture notes consistent with module interfaces

## Non-Goals

- Cross-platform ports outside Windows and AutoIt3
