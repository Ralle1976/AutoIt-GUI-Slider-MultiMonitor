# Contributing to AutoIt-GUI-Slider-MultiMonitor

Contributions are welcome when kept focused, verifiable, and clean.

## Workflow

1. **One issue = one small PR:** Open or reference an existing issue before starting larger changes, and keep each pull request focused on a single topic.
2. **Fork and branch:** Create a topic branch from the default branch.
3. **Sign off commits (DCO):** Every commit must include a Developer Certificate of Origin sign-off:
   ```bash
   git commit -s -m "fix: concise description"
   ```
4. **Verify before opening a PR:**
   - Include reproduction steps or test verification for bug fixes and new behavior.
   - Follow the existing code style and formatting in the touched files.
   - Run the repository hygiene check and ensure it passes with `0 findings`:
     ```bash
     python scripts/check_public_hygiene.py
     ```
   - On Windows with AutoIt v3 installed, run the complete test & build gate and ensure it passes all checks:
     ```bash
     python scripts/run_checks.py
     ```
     The gate runs Au3Check in strict mode (every variable must be declared before use),
     compiles `src/main.au3` for x86 and x64 and executes the scripts under `tests/`. It needs
     an interactive desktop session because some tests open windows that the gate closes automatically.
     If AutoIt is not installed in the default location, pass its folder with `--autoit-dir` or set `AUTOIT_DIR`.

## Review Gate

All pull requests require maintainer review (`@Ralle1976`) and a passing CI hygiene check before merge.
