#!/usr/bin/env python3
"""One-command test & build gate for AutoIt-GUI-Slider-MultiMonitor.

Runs, in order:
- Public repository hygiene (scripts/check_public_hygiene.py)
- The offline check suite (tests/run_checks.py, deterministic, no AutoIt)
- AutoIt syntax check (Au3Check, strict mode) over every .au3 file in the tree
- Build smoke test: src/main.au3 compiled with Aut2Exe for x86 and x64 (no UPX)
- Test scripts under tests/; windows opened by a test are closed automatically

The AutoIt toolchain directory is resolved from --autoit-dir, the AUTOIT_DIR
environment variable or the usual install locations. Checks that need the
toolchain count as failed when it cannot be found.
"""

from __future__ import annotations

import argparse
import ctypes
import os
import pathlib
import re
import struct
import subprocess
import sys
import tempfile
import threading
import time
from collections.abc import Callable
from ctypes import wintypes

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
MAIN_SCRIPT = REPO_ROOT / "src" / "main.au3"
TIMEOUT = 120  # seconds per external process

# (script, seconds to let it run before its windows are closed; None = unattended)
TESTS = (
    ("tests/debug_monitors.au3", None),
    ("tests/test_monitor_detection.au3", None),
    ("tests/test_dpi_scaling.au3", None),
    ("tests/test_visual_layout.au3", None),
    ("tests/test_visual_helpers.au3", None),
    ("tests/test_auto_slide.au3", 3.0),
    ("tests/test_monitor_debug.au3", 1.0),
    ("tests/test_slide_geometry.au3", None),
    ("tests/test_slide_lifecycle.au3", None),
    ("tests/test_slider_facade.au3", None),
    ("tests/capture_proof.au3", None),
)
# Log level prefix of _LogError() and the error text the tests print themselves
FAILURE_MARKERS = ("[error", "fehler")
PE_MACHINES = {"/x86": 0x014C, "/x64": 0x8664}
WM_CLOSE = 0x0010

Result = tuple[list[str], list[str]]  # (info lines, problems; problems = failed)


def decode(data: bytes) -> str:
    # AutoIt tools write ANSI text in the system code page.
    return data.decode("mbcs", errors="replace")


def run(cmd: list[str], cwd: pathlib.Path | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, cwd=cwd, capture_output=True, timeout=TIMEOUT)


def find_autoit_dir(explicit: str | None) -> pathlib.Path | None:
    candidates: list[pathlib.Path] = []
    for value in (explicit, os.environ.get("AUTOIT_DIR")):
        if value:
            candidates.append(pathlib.Path(value))
    for env in ("ProgramFiles(x86)", "ProgramFiles"):
        if os.environ.get(env):
            candidates.append(pathlib.Path(os.environ[env]) / "AutoIt3")
    # Unpacked portable installs, newest version first
    candidates += sorted(
        (pathlib.Path.home() / "tools").glob("autoit-v*/install"),
        key=lambda path: [int(n) for n in re.findall(r"\d+", path.parent.name)],
        reverse=True,
    )
    return next((path for path in candidates if (path / "Au3Check.exe").is_file()), None)


def check_hygiene() -> Result:
    proc = run([sys.executable, "scripts/check_public_hygiene.py"], cwd=REPO_ROOT)
    if proc.returncode == 0:
        return decode(proc.stdout).strip().splitlines(), []
    return [], decode(proc.stderr + proc.stdout).strip().splitlines()


def check_offline_gate() -> Result:
    # Reuse the deterministic offline suite instead of duplicating it.
    proc = run([sys.executable, "tests/run_checks.py"], cwd=REPO_ROOT)
    text = (proc.stdout + proc.stderr).decode("utf-8", errors="replace").strip().splitlines()
    if proc.returncode == 0:
        return ["offline suite green"], []
    return [], text


def check_au3check(au3check: pathlib.Path) -> Result:
    # Every file is checked on its own, started from its folder with the bare
    # name - the way the interpreter runs it.
    listed = run(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "*.au3"],
        cwd=REPO_ROOT,
    )
    files = [REPO_ROOT / entry for entry in listed.stdout.decode("utf-8").split("\0") if entry]
    if not files:
        return [], ["no .au3 files listed by git"]

    problems: list[str] = []
    failed = 0
    for path in files:
        proc = run([str(au3check), "-q", "-d", path.name], cwd=path.parent)
        if proc.returncode != 0:
            failed += 1
            rel = path.relative_to(REPO_ROOT).as_posix()
            problems.append(f"{rel} (exit code {proc.returncode})")
            problems += decode(proc.stdout + proc.stderr).strip().splitlines()
    return [f"{len(files) - failed}/{len(files)} file(s) clean (strict mode)"], problems


def pe_machine(path: pathlib.Path) -> int:
    with path.open("rb") as stream:
        dos = stream.read(64)
        if len(dos) < 64 or dos[:2] != b"MZ":
            return 0
        stream.seek(struct.unpack_from("<I", dos, 0x3C)[0])
        pe = stream.read(6)
    return struct.unpack("<H", pe[4:6])[0] if len(pe) == 6 else 0


def check_build(aut2exe: pathlib.Path) -> Result:
    problems: list[str] = []
    with tempfile.TemporaryDirectory(prefix="gui-slider-build-") as tmp:
        for arch, machine in PE_MACHINES.items():
            out = pathlib.Path(tmp) / f"main-{arch.lstrip('/')}.exe"
            proc = run([str(aut2exe), "/in", str(MAIN_SCRIPT), "/out", str(out), "/nopack", arch])
            found = pe_machine(out) if out.is_file() else 0
            if proc.returncode != 0 or found != machine:
                problems.append(
                    f"src/main.au3 {arch}: exit code {proc.returncode}, "
                    f"PE machine 0x{found:04X} (expected 0x{machine:04X})"
                )
                problems += decode(proc.stdout + proc.stderr).strip().splitlines()
    info = [] if problems else [f"src/main.au3 compiled for {', '.join(PE_MACHINES)} without UPX"]
    return info, problems


def close_windows(pid: int) -> None:
    user32 = ctypes.windll.user32

    def close(hwnd: int, _: int) -> bool:
        owner = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(owner))
        if owner.value == pid and user32.IsWindowVisible(hwnd):
            user32.PostMessageW(hwnd, WM_CLOSE, 0, 0)
        return True

    callback = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)(close)
    user32.EnumWindows(callback, 0)


def close_windows_after(pid: int, delay: float, finished: threading.Event) -> None:
    time.sleep(delay)
    while not finished.wait(0.5):
        close_windows(pid)


def run_test(autoit3: pathlib.Path, script: pathlib.Path, close_after: float | None) -> list[str]:
    proc = subprocess.Popen(
        [str(autoit3), "/ErrorStdOut", script.name],
        cwd=script.parent,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    finished = threading.Event()
    if close_after is not None:
        args = (proc.pid, close_after, finished)
        threading.Thread(target=close_windows_after, args=args, daemon=True).start()
    try:
        output = proc.communicate(timeout=TIMEOUT)[0]
    except subprocess.TimeoutExpired:
        proc.kill()
        return [f"timed out after {TIMEOUT}s"] + decode(proc.communicate()[0]).splitlines()
    finally:
        finished.set()

    text = decode(output)
    failed = proc.returncode != 0 or any(marker in text.lower() for marker in FAILURE_MARKERS)
    if not failed:
        return []
    return [f"exit code {proc.returncode}"] + text.strip().splitlines()


def check_tests(autoit3: pathlib.Path) -> Result:
    problems: list[str] = []
    failed = 0
    for rel, close_after in TESTS:
        found = run_test(autoit3, REPO_ROOT / rel, close_after)
        if found:
            failed += 1
            problems.append(rel)
            problems += found
    return [f"{len(TESTS) - failed}/{len(TESTS)} test script(s) passed"], problems


def toolchain_missing() -> Result:
    return [], ["AutoIt toolchain not found; pass --autoit-dir or set AUTOIT_DIR"]


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument(
        "--autoit-dir",
        help="folder with Au3Check.exe, AutoIt3.exe and Aut2Exe/Aut2exe.exe "
        "(default: AUTOIT_DIR or the usual install locations)",
    )
    args = parser.parse_args()

    autoit_dir = find_autoit_dir(args.autoit_dir)
    checks: list[tuple[str, Callable[[], Result]]] = [
        ("hygiene", check_hygiene),
        ("offline checks", check_offline_gate),
    ]
    if autoit_dir is None:
        checks += [(name, toolchain_missing) for name in ("au3check", "build", "tests")]
    else:
        print(f"AutoIt toolchain: {autoit_dir}")
        checks += [
            ("au3check", lambda: check_au3check(autoit_dir / "Au3Check.exe")),
            ("build", lambda: check_build(autoit_dir / "Aut2Exe" / "Aut2exe.exe")),
            ("tests", lambda: check_tests(autoit_dir / "AutoIt3.exe")),
        ]

    failed = 0
    for name, check in checks:
        try:
            info, problems = check()
        except (OSError, subprocess.TimeoutExpired) as exc:
            info, problems = [], [f"{type(exc).__name__}: {exc}"]
        print(f"[{'FAIL' if problems else 'PASS'}] {name}")
        for line in info:
            print(f"       {line}")
        for line in problems:
            print(f"         {line}")
        failed += bool(problems)

    verdict = "FAILED" if failed else "PASSED"
    print(f"Gate {verdict}: {len(checks) - failed}/{len(checks)} check(s) passed.")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
