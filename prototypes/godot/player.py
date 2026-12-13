"""Start the player app: python player.py [pack.json] [--seed 329] [--start A4_turn_limit] [--skin skin.json] [--logs folder]"""
import argparse
import subprocess
import sys
from pathlib import Path

from run import PROJECT, add_godot_option


def main():
    def full_path(text):
        return Path(text).resolve()

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", nargs="?", type=full_path, help="default: the reference battle")
    parser.add_argument("--seed", type=int, help="fill in the seed, which can still be changed")
    parser.add_argument("--start", help="a shared script whose starting state to use, such as A4_turn_limit")
    parser.add_argument("--skin", type=full_path, help="a skin file to start with")
    parser.add_argument("--logs", type=full_path, help="the folder that Save log uses")
    parser.add_argument("--size", default="1280x800", help="the window's size, such as 844x390")
    add_godot_option(parser)
    args = parser.parse_args()
    if not args.godot:
        print("Godot was not found. Set GODOT or use --godot.", file=sys.stderr)
        return 2
    command = [args.godot, "--path", str(PROJECT), "--resolution", args.size, "res://player/player.tscn", "--"]
    command += [f"--{name}={getattr(args, name)}" for name in ("seed", "start", "skin", "logs") if getattr(args, name) is not None]
    command += [str(args.pack)] if args.pack else []
    return subprocess.run(command).returncode


if __name__ == "__main__":
    sys.exit(main())
