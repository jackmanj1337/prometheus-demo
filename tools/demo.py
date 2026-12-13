"""Shared commands for the demo. Uses only the Python standard library."""
import argparse
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = "milestone-0.sha256"


def check_kit(root=ROOT):
    """Return a list of problems with the frozen files."""
    listed = {}
    for line in (root / MANIFEST).read_text(encoding="utf-8").splitlines():
        digest, name = line.split("  ", 1)
        listed[name] = digest
    present = {
        p.relative_to(root).as_posix()
        for p in (root / "milestone-0").rglob("*")
        if p.is_file()
    }
    problems = [f"missing: {name}" for name in sorted(listed.keys() - present)]
    problems += [f"not part of the frozen set: {name}" for name in sorted(present - listed.keys())]
    for name in sorted(listed.keys() & present):
        if hashlib.sha256((root / name).read_bytes()).hexdigest() != listed[name]:
            problems.append(f"changed: {name}")
    return problems


def first_difference(expected, actual, at=""):
    """Describe the first difference, or return None. Keeps 6, 6.0 and true distinct."""
    if type(expected) is not type(actual):
        return f"{at or '/'}: expected {expected!r}, got {actual!r}"
    if isinstance(expected, dict):
        if expected.keys() != actual.keys():
            return f"{at or '/'}: expected fields {sorted(expected)}, got {sorted(actual)}"
        pairs = [(key, expected[key], actual[key]) for key in expected]
    elif isinstance(expected, list):
        pairs = [(i, e, a) for i, (e, a) in enumerate(zip(expected, actual))]
    else:
        return None if expected == actual else f"{at or '/'}: expected {expected!r}, got {actual!r}"
    for key, e, a in pairs:
        found = first_difference(e, a, f"{at}/{key}")
        if found:
            return found
    if len(expected) != len(actual):
        return f"{at or '/'}: expected {len(expected)} entries, got {len(actual)}"
    return None


def compare(folder, root=ROOT):
    """Return (script id, problem or None) for every expected log."""
    results = []
    for path in sorted((root / "milestone-0" / "expected").glob("*.json")):
        expected = json.loads(path.read_text(encoding="utf-8"))
        try:
            actual = json.loads((Path(folder) / path.name).read_text(encoding="utf-8"))
            problem = first_difference(expected, actual)
        except FileNotFoundError:
            problem = "no log found"
        except ValueError as error:
            problem = f"not valid JSON: {error}"
        results.append((path.stem, problem))
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("setup", help="check Python and the shared files")
    commands.add_parser("compare", help="compare battle logs").add_argument("folder")
    args = parser.parse_args()
    if sys.version_info < (3, 10):
        print("Python 3.10 or newer is needed.")
        return 1
    if args.command == "setup":
        problems = check_kit()
        print("\n".join(problems) or "Ready. Every frozen file matches its approved version.")
        return bool(problems)
    results = compare(args.folder)
    for name, problem in results:
        print(f"{'FAIL' if problem else 'ok  '} {name}{': ' + problem if problem else ''}")
    failed = sum(1 for _, problem in results if problem)
    print(f"{len(results) - failed} of {len(results)} logs match.")
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
