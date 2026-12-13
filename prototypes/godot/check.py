"""Run the tests, then the shared scripts twice, and compare the logs with the expected ones."""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from run import PROJECT, add_godot_option, godot_command, run_godot

ROOT = PROJECT.parent.parent
KIT = ROOT / "milestone-0"


def demo(*arguments):
    return subprocess.run([sys.executable, str(ROOT / "tools" / "demo.py"), *arguments]).returncode


def contents(folder):
    return {path.name: path.read_bytes() for path in folder.iterdir()}


def tests_pass(godot):
    """Run each test file in its own Godot, several at once."""
    def run_file(path):
        command = godot_command(godot, "headless/run_tests.gd")
        done = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", timeout=300, env=os.environ | {"TESTS": path.stem})
        return done.returncode, done.stdout, done.stderr

    files = [path for path in (PROJECT / "tests").glob("test_*.gd") if path.stem != "test_case"]
    with ThreadPoolExecutor() as pool:
        runs = list(pool.map(run_file, files))
    passed = 0
    for code, output, errors in runs:
        *details, summary = output.strip().splitlines() or [""]
        counted = re.match(r"(\d+) tests passed", summary)
        passed += int(counted[1]) if counted else 0
        if code:
            print(*details, summary, errors, sep="\n")
    print(f"{passed} tests passed in {len(files)} files.")
    return not any(code for code, _, _ in runs)


def broken_packs_agree(godot):
    """Check every sample through the command a person would use."""
    samples = KIT / "broken-packs"
    expected = json.loads((samples / "expected.json").read_text(encoding="utf-8"))

    def check_pack(name):
        command = godot_command(godot, "headless/check_pack.gd", samples / name)
        return subprocess.run(command, capture_output=True, text=True, encoding="utf-8", timeout=60).stdout

    with ThreadPoolExecutor(4) as pool:
        outputs = list(pool.map(check_pack, expected))
    wrong = []
    for (name, answer), output in zip(expected.items(), outputs):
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
    if not args.godot:
        print("Godot was not found. Set GODOT or use --godot.", file=sys.stderr)
        return 2
    if not tests_pass(args.godot):
        failed.append("tests")
    if not broken_packs_agree(args.godot):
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
