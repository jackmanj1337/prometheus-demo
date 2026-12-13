"""Run every check for the Flutter prototype. Standard library only.

Usage: python prototypes/flutter/check.py [--dart PATH]
Dart is found through --dart, then the DART variable, then PATH.
"""
import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
BATTLE = HERE / "battle"
MILESTONE = ROOT / "milestone-0"
LOGS = HERE / "build" / "logs"


def run(title, *command, cwd=BATTLE):
    print(f"\n== {title}", flush=True)
    code = subprocess.run([str(part) for part in command], cwd=cwd).returncode
    if code:
        sys.exit(f"FAILED: {title} (exit code {code})")


def read_logs(folder):
    return {path.name: path.read_bytes() for path in folder.glob("*.json")}


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dart", default=os.environ.get("DART") or "dart")
    dart = shutil.which(parser.parse_args().dart)
    if not dart:
        sys.exit("Dart was not found. Pass --dart PATH or set DART.")

    shared = ROOT / "tools" / "demo.py"
    run("Shared files", sys.executable, shared, "setup", cwd=ROOT)
    run("Packages", dart, "pub", "get", "--enforce-lockfile")
    run("Formatting", dart, "format", "--output=none", "--set-exit-if-changed", ".")
    run("Analysis", dart, "analyze", "--fatal-infos")
    run("Tests", dart, "test")

    # Old logs must not hide a runner that stopped writing them.
    shutil.rmtree(LOGS, ignore_errors=True)
    folders = [LOGS / "run-1", LOGS / "run-2"]
    for folder in folders:
        run(
            f"Headless {folder.name}", dart, "run", "bin/run_scripts.dart",
            MILESTONE / "reference-battle.json", MILESTONE / "action-scripts.json", folder,
        )
    run("Expected logs", sys.executable, shared, "compare", folders[0], cwd=ROOT)

    first, second = map(read_logs, folders)
    if not first or first != second:
        sys.exit("FAILED: two separate runs wrote different logs")
    print(f"\nAll checks passed. {len(first)} logs were identical in two separate runs.")


if __name__ == "__main__":
    main()
