"""Test the battle rules and compare every log. Needs Python 3.10 and the .NET 10 SDK.

Run `python prototypes/avalonia/check.py` from any folder. The .NET SDK comes from
DOTNET_ROOT when that is set, and from PATH otherwise.
"""
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
KIT = ROOT / "milestone-0"
OUT = HERE / "out" / "check"
RUNNER = HERE / "src/Prometheus.Runner/bin/Release/net10.0/Prometheus.Runner.dll"


def find_dotnet():
    root = os.environ.get("DOTNET_ROOT")
    if root:
        path = shutil.which("dotnet", path=root)
        if not path:
            sys.exit(f"DOTNET_ROOT is set to {root}, but dotnet is not there.")
        return path
    return shutil.which("dotnet") or sys.exit("Install the .NET 10 SDK, or set DOTNET_ROOT to its folder.")


def run(title, *command):
    print(f"\n== {title}", flush=True)
    code = subprocess.run([str(part) for part in command], cwd=HERE).returncode
    if code:
        sys.exit(f"\nFAILED: {title} (exit code {code})")


def main():
    dotnet = find_dotnet()
    demo = ROOT / "tools/demo.py"
    run("Shared files", sys.executable, demo, "setup")
    run("Rule tests", dotnet, "test", "Prometheus.slnx", "-c", "Release", "--nologo", "-v", "quiet")

    shutil.rmtree(OUT, ignore_errors=True)
    for name in ("first", "second"):
        run(f"Headless runner, {name} run", dotnet, RUNNER,
            KIT / "reference-battle.json", KIT / "action-scripts.json", OUT / name)
    run("Comparison with the expected logs", sys.executable, demo, "compare", OUT / "first")

    print("\n== Repeated runs", flush=True)
    first, second = ({p.name: p.read_bytes() for p in (OUT / name).iterdir()} for name in ("first", "second"))
    changed = sorted(name for name in first.keys() | second.keys() if first.get(name) != second.get(name))
    if changed:
        sys.exit(f"FAILED: the second run differs in {', '.join(changed)}")
    print(f"Both runs wrote the same {len(first)} files, byte for byte.")
    print("\nAll checks passed.")


if __name__ == "__main__":
    main()
