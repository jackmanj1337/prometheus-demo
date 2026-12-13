"""Build the editor and player app for this computer and pack each for sharing.

Usage: python prototypes/flutter/package.py [--dart PATH] [--measure]

Writes one archive per app to prototypes/flutter/build/packages/. It builds for
Windows on Windows and for Linux on Linux. --measure also starts each app five
times and prints how long its window takes to appear and the memory it uses.
Standard library only.
"""
import argparse
import ctypes
import os
import platform
import shutil
import statistics
import subprocess
import sys
import time
from pathlib import Path

from check import HERE, ROOT, find_tools, run

PACKAGES = HERE / "build" / "packages"
IS_WINDOWS = os.name == "nt"
SYSTEM = "windows" if IS_WINDOWS else "linux"
PROGRAM = ".exe" if IS_WINDOWS else ""
STARTS = 5


def size_of(folder):
    return sum(path.stat().st_size for path in folder.rglob("*") if path.is_file())


def pack(name, flutter):
    """Return the folder that the archive holds."""
    app = HERE / name
    run(f"Packages: {name}", flutter, "pub", "get", "--enforce-lockfile", cwd=app)
    run(f"Build: {name}", flutter, "build", SYSTEM, "--release", "--no-pub", cwd=app)
    if IS_WINDOWS:
        [built] = app.glob("build/windows/*/runner/Release")
    else:
        [built] = app.glob("build/linux/*/release/bundle")
    machine = {"AMD64": "x64", "x86_64": "x64", "aarch64": "arm64", "ARM64": "arm64"}[platform.machine()]
    folder = PACKAGES / f"prometheus-{name}-{SYSTEM}-{machine}"
    shutil.rmtree(folder, ignore_errors=True)
    shutil.copytree(built, folder)
    shutil.copy(ROOT / "LICENSE", folder)
    shutil.copy(HERE / "DEPENDENCIES.md", folder)
    shutil.copy(HERE / "board" / "assets" / "art" / "SOURCES.md", folder / "ART_SOURCES.md")
    # A tar file keeps the permission to run the program.
    archive = Path(shutil.make_archive(str(folder), "zip" if IS_WINDOWS else "gztar", PACKAGES, folder.name))
    print(f"{archive.name}: {archive.stat().st_size / 1e6:.1f} MB, {size_of(folder) / 1e6:.1f} MB unpacked")
    return folder


def windows_shown(process):
    """Whether [process] shows a window. Both apps wait for their first frame."""
    if IS_WINDOWS:
        user, found = ctypes.windll.user32, []

        @ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
        def look(window, _):
            owner = ctypes.c_ulong()
            user.GetWindowThreadProcessId(ctypes.c_void_p(window), ctypes.byref(owner))
            if owner.value == process.pid and user.IsWindowVisible(ctypes.c_void_p(window)):
                found.append(window)
            return True

        user.EnumWindows(look, None)
        return bool(found)
    return count_x_windows() > windows_shown.before


def count_x_windows():
    """Count visible top windows. Needs an X display with nothing else going on."""
    x = ctypes.CDLL("libX11.so.6")
    x.XOpenDisplay.restype = ctypes.c_void_p
    display = ctypes.c_void_p(x.XOpenDisplay(None))
    if not display:
        sys.exit("No X display to measure on. Try: xvfb-run python3 prototypes/flutter/package.py --measure")
    x.XDefaultRootWindow.restype = ctypes.c_ulong
    root, parent, count = ctypes.c_ulong(), ctypes.c_ulong(), ctypes.c_uint()
    children = ctypes.POINTER(ctypes.c_ulong)()
    x.XQueryTree(
        display, ctypes.c_ulong(x.XDefaultRootWindow(display)), ctypes.byref(root),
        ctypes.byref(parent), ctypes.byref(children), ctypes.byref(count),
    )
    shown = 0
    for window in children[: count.value]:
        # In XWindowAttributes, the width is at byte 8 and map_state at 92, where
        # 2 means visible. GTK also shows a helper window of one pixel.
        attributes = ctypes.create_string_buffer(256)
        x.XGetWindowAttributes(display, ctypes.c_ulong(window), attributes)
        width, state = (ctypes.c_int.from_buffer(attributes, at).value for at in (8, 92))
        shown += state == 2 and width > 100
    x.XCloseDisplay(display)
    return shown


def memory_of(pids):
    """Return private megabytes in use, and megabytes with what is shared."""
    if IS_WINDOWS:
        listed = ",".join(map(str, pids))
        script = (
            f"$all = Get-Process -Id {listed}; "
            "($all | Measure-Object PrivateMemorySize64 -Sum).Sum; "
            "($all | Measure-Object WorkingSet64 -Sum).Sum"
        )
        text = subprocess.run(
            ["powershell", "-NoProfile", "-Command", script], capture_output=True, text=True, check=True,
        ).stdout
        private, whole = map(int, text.split())
        return private / 1e6, whole / 1e6
    private = whole = 0
    for pid in pids:
        for line in Path(f"/proc/{pid}/smaps_rollup").read_text().splitlines()[1:]:
            name, number = line.split()[:2]
            private += int(number) * 1024 * name.startswith("Private_")
            whole += int(number) * 1024 * (name == "Rss:")
    return private / 1e6, whole / 1e6


def measure(name, folder):
    program = folder / f"prometheus_{name}{PROGRAM}"
    starts, memories = [], []
    for _ in range(STARTS):
        if not IS_WINDOWS:
            windows_shown.before = count_x_windows()
        begin = time.perf_counter()
        process = subprocess.Popen(
            [program, ROOT / "milestone-0" / "reference-battle.json"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        try:
            while not windows_shown(process):
                if process.poll() is not None or time.perf_counter() - begin > 60:
                    sys.exit(f"FAILED: the {name} showed no window")
                time.sleep(0.002)
            starts.append((time.perf_counter() - begin) * 1000)
            time.sleep(5)
            memories.append(memory_of([process.pid]))
        finally:
            process.kill()
            process.wait()
    print(f"{name}: window after {' '.join(f'{start:.0f}' for start in starts)} ms, median {statistics.median(starts):.0f} ms")
    private, whole = (statistics.median(values) for values in zip(*memories))
    print(f"{name}: {private:.0f} MB private, {whole:.0f} MB with shared, 5 seconds after starting")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dart", default=os.environ.get("DART") or "dart")
    parser.add_argument("--measure", action="store_true")
    options = parser.parse_args()
    _, flutter = find_tools(options.dart)
    PACKAGES.mkdir(parents=True, exist_ok=True)
    folders = {name: pack(name, flutter) for name in ("player", "editor")}
    if options.measure:
        print()
        for name, folder in folders.items():
            measure(name, folder)


if __name__ == "__main__":
    main()
