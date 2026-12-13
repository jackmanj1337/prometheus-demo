"""Test the rules, the editor and the player app, check every broken pack and compare every log. Needs Python 3.10 and the .NET 10 SDK.

Run `python prototypes/avalonia/check.py` from any folder. The .NET SDK comes from
DOTNET_ROOT when that is set, and from PATH otherwise.

Add --browser to also build the browser player and play every script in a real Chrome or Edge, which takes
about four minutes more. That needs the wasm-tools workload.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys

from build import build_web
from dotnet_tools import HERE, find_dotnet, run

ROOT = HERE.parent.parent
KIT = ROOT / "milestone-0"
OUT = HERE / "out" / "check"
RUNNER = HERE / "src/Prometheus.Runner/bin/Release/net10.0/Prometheus.Runner.dll"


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


def check_app_logs(title, folder, played=True):
    """Compare logs with the shared answers.

    Two scripts expect a rejection. They cannot be played, because the app never offers an illegal action.
    """
    print(f"\n== {title}", flush=True)
    expected = {p.name: json.loads(p.read_text(encoding="utf-8")) for p in (KIT / "expected").glob("*.json")}
    expected = {name: log for name, log in expected.items() if not (played and log["rejected"])}
    saved = {p.name: json.loads(p.read_text(encoding="utf-8")) for p in folder.glob("*.json")}
    wrong = sorted(name for name in expected.keys() | saved.keys() if expected.get(name) != saved.get(name))
    if wrong:
        sys.exit(f"FAILED: {', '.join(wrong)}")
    print(f"{len(saved)} of {len(expected)} match.")


def check_browser(dotnet):
    build_web(dotnet)
    logs = OUT / "browser"
    os.environ["PROMETHEUS_BROWSER_LOGS"] = str(logs)
    os.environ.setdefault("PROMETHEUS_PYTHON", sys.executable)
    run("Browser tests", dotnet, "test", "tests/Prometheus.Browser.Tests", "-c", "Release", "--nologo", "-v", "quiet")
    check_app_logs("Logs downloaded after playing by touch in the browser", logs / "played")
    check_app_logs("Logs from the rules in the browser", logs / "rules", played=False)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--browser", action="store_true")
    browser = parser.parse_args().browser
    dotnet = find_dotnet()
    demo = ROOT / "tools/demo.py"
    run("Shared files", sys.executable, demo, "setup")
    shutil.rmtree(OUT, ignore_errors=True)
    os.environ["PROMETHEUS_APP_LOGS"] = str(OUT / "app")
    run("Rule, editor and player tests", dotnet, "test", "Prometheus.slnx", "-c", "Release", "--nologo", "-v", "quiet")
    check_app_logs("Logs saved by the player app", OUT / "app")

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
    if browser:
        check_browser(dotnet)
    print("\nAll checks passed.")


if __name__ == "__main__":
    main()
