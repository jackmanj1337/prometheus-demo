"""Check one pack: python check_pack.py <pack.json>

Prints {"opens_for_editing": ..., "problems": [{"code": ..., "at": ...}]}. A file
that is not JSON has no problem codes and a "message" instead.
Exits with 0 for a pack that can be played, 1 for one with problems, and 2 if the
check itself could not run.
"""
import argparse
import sys
from pathlib import Path

from run import add_godot_option, run_godot


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pack", type=lambda text: Path(text).resolve())
    add_godot_option(parser)
    args = parser.parse_args()
    return run_godot(args.godot, "headless/check_pack.gd", args.pack)


if __name__ == "__main__":
    sys.exit(main())
