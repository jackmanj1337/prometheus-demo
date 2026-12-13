"""Test the rules, the editor and the player app, check every broken pack and compare every log. Needs Python 3.10 and the .NET 10 SDK.

Run `python prototypes/avalonia/check.py` from any folder. The .NET SDK comes from
DOTNET_ROOT when that is set, and from PATH otherwise.
"""
import json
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


def check_broken_packs(dotnet):
    """Give every shared pack to the check command and compare its answers."""
    print("\n== Broken packs", flush=True)
    expected = json.loads((KIT / "broken-packs/expected.json").read_text(encoding="utf-8"))
    answers = {KIT / "broken-packs" / name: answer for name, answer in expected.items()}
    answers[KIT / "reference-battle.json"] = {"opens_for_editing": True, "problems": []}
    for pack, answer in answers.items():
        result = subprocess.run([dotnet, str(RUNNER), "check", str(pack)], capture_output=True, encoding="utf-8")
        if not result.stdout or json.loads(result.stdout) != answer or result.returncode != (1 if answer["problems"] else 0):
            sys.exit(f"FAILED: {pack.name}\nexpected {answer}\ngot {result.stdout}{result.stderr}")
    print(f"{len(expected)} broken packs give the expected code and location. The reference pack has no problems.")


def check_app_logs(folder):
    """Compare what the player app saved, after playing through its window, with the shared answers.

    The two scripts that expect a rejection are not here, because the app never offers an illegal action.
    """
    print("\n== Logs saved by the player app", flush=True)
    expected = {p.name: json.loads(p.read_text(encoding="utf-8")) for p in (KIT / "expected").glob("*.json")}
    expected = {name: log for name, log in expected.items() if not log["rejected"]}
    saved = {p.name: json.loads(p.read_text(encoding="utf-8")) for p in folder.glob("*.json")}
    wrong = sorted(name for name in expected.keys() | saved.keys() if expected.get(name) != saved.get(name))
    if wrong:
        sys.exit(f"FAILED: {', '.join(wrong)}")
    print(f"{len(saved)} of {len(expected)} match.")


def main():
    dotnet = find_dotnet()
    demo = ROOT / "tools/demo.py"
    run("Shared files", sys.executable, demo, "setup")
    shutil.rmtree(OUT, ignore_errors=True)
    os.environ["PROMETHEUS_APP_LOGS"] = str(OUT / "app")
    run("Rule, editor and player tests", dotnet, "test", "Prometheus.slnx", "-c", "Release", "--nologo", "-v", "quiet")
    check_app_logs(OUT / "app")

    check_broken_packs(dotnet)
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
