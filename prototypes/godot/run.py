"""Headless runner: python run.py <pack.json> <scripts.json> <output folder>

Godot comes from --godot, then the GODOT environment variable, then the PATH.
"""
import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parent


def add_godot_option(parser):
    default = os.environ.get("GODOT") or shutil.which("godot")
    parser.add_argument("--godot", default=default, help="path to Godot 4.6.3 (default: the GODOT variable)")


def godot_command(godot, script, *arguments):
    """The command that runs one project script without graphics."""
    # Godot changes folder to the project, so every path must be absolute.
    return [godot, "--headless", "--no-header", "--path", str(PROJECT), "--script", f"res://{script}", "--", *map(str, arguments)]


def run_godot(godot, script, *arguments):
    """Run one project script without graphics and return its exit code."""
    if not godot:
        print("Godot was not found. Set GODOT or use --godot.", file=sys.stderr)
        return 2
    try:
        return subprocess.run(godot_command(godot, script, *arguments), timeout=300).returncode
    except OSError as error:
        print(f"Cannot start Godot: {error}", file=sys.stderr)
    except subprocess.TimeoutExpired:
        print("Godot did not finish within 5 minutes.", file=sys.stderr)
    return 2


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("pack", "scripts", "output"):
        parser.add_argument(name, type=lambda text: Path(text).resolve())
    add_godot_option(parser)
    args = parser.parse_args()
    return run_godot(args.godot, "headless/run_scripts.gd", args.pack, args.scripts, args.output)


if __name__ == "__main__":
    sys.exit(main())
