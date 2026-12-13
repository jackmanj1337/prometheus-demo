"""Run the tests, then the shared scripts twice, and compare the logs with the expected ones."""
import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

from run import PROJECT, add_godot_option, godot_command, run_godot

ROOT = PROJECT.parent.parent
KIT = ROOT / "milestone-0"


def demo(*arguments):
    return subprocess.run([sys.executable, str(ROOT / "tools" / "demo.py"), *arguments]).returncode


def contents(folder):
    return {path.name: path.read_bytes() for path in folder.iterdir()}


def broken_packs_agree(godot):
    """Check every sample through the command a person would use."""
    samples = KIT / "broken-packs"
    expected = json.loads((samples / "expected.json").read_text(encoding="utf-8"))
    wrong = []
    for name, answer in expected.items():
        command = godot_command(godot, "headless/check_pack.gd", samples / name)
        output = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", timeout=60).stdout
        try:
            right = json.loads(output) == answer
        except ValueError:
            right = False
        if not right:
            wrong.append(name)
            print(f"FAIL {name}: {output}")
    print(f"{len(expected) - len(wrong)} of {len(expected)} broken packs gave the expected problem.")
    return not wrong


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
    if not args.godot or not broken_packs_agree(args.godot):
        failed.append("broken packs")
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
