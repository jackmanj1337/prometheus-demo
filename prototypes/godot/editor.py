"""Start the editor: python editor.py [pack.json]"""
import argparse
import subprocess
import sys
from pathlib import Path

from run import PROJECT, add_godot_option


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", nargs="?", type=lambda text: Path(text).resolve(), help="default: the reference battle")
    add_godot_option(parser)
    args = parser.parse_args()
    if not args.godot:
        print("Godot was not found. Set GODOT or use --godot.", file=sys.stderr)
        return 2
    command = [args.godot, "--path", str(PROJECT), "--", *([str(args.pack)] if args.pack else [])]
    return subprocess.run(command).returncode


if __name__ == "__main__":
    sys.exit(main())
