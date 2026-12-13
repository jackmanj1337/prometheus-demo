"""Run every check for the Flutter prototype. Standard library only.

Usage: python prototypes/flutter/check.py [--dart PATH] [--rules-only]
Dart is found through --dart, then the DART variable, then PATH. Flutter is
expected beside it, as in the Flutter SDK. --rules-only needs Dart alone.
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
APPS = [HERE / "board", HERE / "play", HERE / "editor", HERE / "player"]
MILESTONE = ROOT / "milestone-0"
LOGS = HERE / "build" / "logs"
# Logs that the player app's tests save through its interface.
PLAYED = HERE / "player" / "build" / "played"


def run(title, *command, cwd=BATTLE):
    print(f"\n== {title}", flush=True)
    code = subprocess.run([str(part) for part in command], cwd=cwd).returncode
    if code:
        sys.exit(f"FAILED: {title} (exit code {code})")


def run_flutter_tests(title, flutter, cwd):
    """Require the final "All tests passed" too.

    On a full disk, a test file once failed to load and Flutter still exited
    with 0.
    """
    print(f"\n== {title}", flush=True)
    command = [flutter, "test", "--no-pub"]
    last = ""
    with subprocess.Popen(
        command, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, encoding="utf-8", errors="replace",
    ) as process:
        for line in process.stdout:
            print(line.encode("ascii", "replace").decode(), end="", flush=True)
            last = line.strip() or last
    if process.returncode or "All tests passed" not in last or " -" in last.split(": ")[0]:
        sys.exit(f"FAILED: {title} (exit code {process.returncode}, ended with: {last})")


def read_logs(folder):
    return {path.name: path.read_bytes() for path in folder.glob("*.json")}


def compare_played(shared, headless):
    """Compare the logs saved in the player app with the frozen ones.

    The app cannot give an illegal command, so the scripts that need one keep
    the headless runner's log.
    """
    played = read_logs(PLAYED)
    full = played.get("FULL_win_from_start.json")
    copies = [name for name in played if name.startswith("FULL_win_from_start-")]
    if not full or not copies or any(played[name] != full for name in copies):
        sys.exit("FAILED: the full battle differs between kinds of input, sizes or skins")
    folder = LOGS / "player"
    shutil.copytree(headless, folder)
    scripts = [name for name in played if name not in copies]
    for name in scripts:
        (folder / name).write_bytes(played[name])
    run("Logs saved in the player app", sys.executable, shared, "compare", folder, cwd=ROOT)
    print(f"{len(scripts)} of these came from the player app, and {len(copies)} more full battles were identical.")


def find_tools(dart, needs_flutter=True):
    dart = shutil.which(dart)
    if not dart:
        sys.exit("Dart was not found. Pass --dart PATH or set DART.")
    flutter = shutil.which("flutter", path=Path(dart).parent)
    if not flutter and needs_flutter:
        sys.exit("Flutter was not found beside Dart. Use the Dart in the Flutter SDK.")
    return dart, flutter


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dart", default=os.environ.get("DART") or "dart")
    parser.add_argument("--rules-only", action="store_true", help="skip everything that needs Flutter")
    options = parser.parse_args()
    dart, flutter = find_tools(options.dart, needs_flutter=not options.rules_only)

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

    shutil.rmtree(PLAYED, ignore_errors=True)
    for app in [] if options.rules_only else APPS:
        name = app.name
        run(f"Packages: {name}", flutter, "pub", "get", "--enforce-lockfile", cwd=app)
        run(f"Formatting: {name}", dart, "format", "--output=none", "--set-exit-if-changed", ".", cwd=app)
        run(f"Analysis: {name}", flutter, "analyze", "--no-pub", cwd=app)
        run_flutter_tests(f"Tests: {name}", flutter, app)

    if not options.rules_only:
        compare_played(shared, folders[0])

    scope = "Rules only. " if options.rules_only else ""
    print(f"\nAll checks passed. {scope}{len(first)} logs were identical in two separate runs.")


if __name__ == "__main__":
    main()
