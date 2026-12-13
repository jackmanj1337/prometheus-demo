"""Measure the built packages: python measure.py [--runs 5]

Run build.py first. It reports, for the desktop programs of this system:
- startup: from launch until the window has drawn its first frames and closed again
- memory: what the program holds after it has been open for 5 seconds
and for every package its size. The browser version is measured by check_browser.py.
"""
import argparse
import os
import re
import statistics
import subprocess
import sys
import time

from build import OUT, PACKAGES, PROGRAMS, size

SYSTEM = "windows" if os.name == "nt" else "linux"


def memory(process):
    """Megabytes: (in physical memory, belonging to this program alone)."""
    if SYSTEM == "windows":
        script = f"$p = Get-Process -Id {process.pid}; $p.WorkingSet64, $p.PrivateMemorySize64"
        output = subprocess.run(["powershell", "-NoProfile", "-Command", script], capture_output=True, text=True, check=True).stdout
        return [int(number) / 1e6 for number in output.split()]
    with open(f"/proc/{process.pid}/smaps_rollup", encoding="ascii") as file:
        found = dict(re.findall(r"(\w+):\s+(\d+) kB", file.read()))
    return [int(found["Rss"]) / 1e3, (int(found["Private_Clean"]) + int(found["Private_Dirty"])) / 1e3]


def startup(program):
    """Seconds. `--quit-after 3` stops Godot after its third frame."""
    started = time.monotonic()
    subprocess.run([program, "--quit-after", "3"], check=True, timeout=60, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return time.monotonic() - started


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runs", type=int, default=5)
    args = parser.parse_args()
    for package in sorted(PACKAGES.glob("*.zip")):
        print(f"{package.name}: {size([package])}")
    for name in PROGRAMS:
        program = OUT / SYSTEM / f"prometheus-{name}" / f"prometheus-{name}{'.exe' if SYSTEM == 'windows' else ''}"
        if not program.exists():
            sys.exit(f"{program} is missing. Run build.py {SYSTEM} first.")
        times = [startup(program) for _ in range(args.runs)]
        process = subprocess.Popen([program], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            time.sleep(5)
            whole, own = memory(process)
        finally:
            process.kill()
        print(f"{name} on {SYSTEM}: {size(program.parent.iterdir())} unpacked, first start {times[0]:.2f} s, "
              f"middle of {args.runs} starts {statistics.median(times):.2f} s, memory {whole:.0f} MB ({own:.0f} MB its own)")


if __name__ == "__main__":
    main()
