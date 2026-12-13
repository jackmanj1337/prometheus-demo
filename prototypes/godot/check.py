"""Run the tests, then the shared scripts twice, and compare the logs with the expected ones."""
import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

from run import PROJECT, add_godot_option, run_godot

ROOT = PROJECT.parent.parent
KIT = ROOT / "milestone-0"


def demo(*arguments):
    return subprocess.run([sys.executable, str(ROOT / "tools" / "demo.py"), *arguments]).returncode


def contents(folder):
    return {path.name: path.read_bytes() for path in folder.iterdir()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    add_godot_option(parser)
    args = parser.parse_args()

    sys.stdout.reconfigure(line_buffering=True)
    failed = []
    if demo("setup"):
        failed.append("shared files")
    if run_godot(args.godot, "headless/run_tests.gd"):
        failed.append("tests")
    with tempfile.TemporaryDirectory() as folder:
        runs = [Path(folder, "first"), Path(folder, "second")]
        for output in runs:
            output.mkdir()
            if run_godot(args.godot, "headless/run_scripts.gd", KIT / "reference-battle.json", KIT / "action-scripts.json", output):
                failed.append("headless runner")
        if demo("compare", str(runs[0])):
            failed.append("expected logs")
        first, second = map(contents, runs)
        if first and first == second:
            print(f"Both runs wrote the same {len(first)} files, byte for byte.")
        else:
            failed.append("repeated runs")
    print(f"FAILED: {', '.join(dict.fromkeys(failed))}." if failed else "All checks passed.")
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
