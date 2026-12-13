"""Build packages: python build.py [web] [windows] [linux]. Without a name, all three.

They go into out/: the browser version in web/, which serve.py serves, and one zip
for each desktop program in packages/. Every system can build all of them. It needs
Godot's export templates.
"""
import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

from run import PROJECT, add_godot_option, godot_command

KIT = PROJECT.parent.parent / "milestone-0"
OUT = PROJECT / "out"
STAGE = OUT / "stage"
EXTRAS = OUT / "extras"
WEB = OUT / "web"
PACKAGES = OUT / "packages"

PARTS = ["battle", "editor", "io", "pack", "player", "sim", "view", "web", "project.godot", "export_presets.cfg"]
SHARED = ["reference-battle.json", "action-scripts.json", "art"]
PROGRAMS = {"editor": "Editor", "player": "Player"}

KEPT_AS_IT_IS = '[remap]\n\nimporter="keep"\n'


def copy(source, target):
    if source.is_dir():
        shutil.copytree(source, target, ignore=shutil.ignore_patterns("*.uid", "_*"))
    else:
        shutil.copyfile(source, target)


def prepare(godot):
    """Make the icons and licences, and a copy of the project that holds the shared files."""
    for folder in (STAGE, EXTRAS):
        shutil.rmtree(folder, ignore_errors=True)
        folder.mkdir(parents=True)
    command = godot_command(godot, "headless/make_extras.gd", KIT / "art", EXTRAS)
    subprocess.run(command, check=True, timeout=120)
    for name in PARTS:
        copy(PROJECT / name, STAGE / name)
    (STAGE / "milestone-0").mkdir()
    for name in SHARED:
        copy(KIT / name, STAGE / "milestone-0" / name)
    # Skins are read as files, so Godot must not turn their images into its own format.
    for image in (STAGE / "milestone-0").rglob("*.png"):
        image.with_name(image.name + ".import").write_text(KEPT_AS_IT_IS, encoding="utf-8")
    copy(EXTRAS / "icon-512.png", STAGE / "icon.png")


def export(godot, preset, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    command = [godot, "--headless", "--no-header", "--path", str(STAGE), "--export-release", preset, str(target)]
    done = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600)
    if done.returncode or not target.exists() or "ERROR" in done.stderr:
        print(done.stdout + done.stderr, file=sys.stderr)
        sys.exit(f"{preset} was not built.")


def build_web(godot):
    shutil.rmtree(WEB, ignore_errors=True)
    export(godot, "Player for browsers", WEB / "index.html")
    for path in [PROJECT / "web" / "manifest.webmanifest", *EXTRAS.iterdir()]:
        copy(path, WEB / path.name)
    files = sorted(path for path in WEB.iterdir() if path.name != "LICENCES.txt")
    digest = hashlib.sha256()
    for path in files:
        digest.update(path.name.encode() + path.read_bytes())
    worker = (PROJECT / "web" / "service-worker.js").read_text(encoding="utf-8")
    worker = worker.replace("$VERSION", digest.hexdigest()[:16])
    worker = worker.replace("$FILES", json.dumps(["./", *(path.name for path in files)]))
    (WEB / "service-worker.js").write_text(worker, encoding="utf-8", newline="\n")
    print(f"{WEB}: {size(WEB.iterdir())}. Serve it with serve.py.")


def build_desktop(godot, system):
    for program, title in PROGRAMS.items():
        name = f"prometheus-{program}"
        folder = OUT / system / name
        shutil.rmtree(folder, ignore_errors=True)
        target = folder / (name + (".exe" if system == "windows" else ""))
        export(godot, f"{title} for {system.capitalize()}", target)
        copy(EXTRAS / "LICENCES.txt", folder / "LICENCES.txt")
        PACKAGES.mkdir(exist_ok=True)
        package = PACKAGES / f"{name}-{system}.zip"
        with zipfile.ZipFile(package, "w", zipfile.ZIP_DEFLATED) as archive:
            for path in sorted(folder.iterdir()):
                entry = zipfile.ZipInfo.from_file(path, f"{name}/{path.name}")
                entry.compress_type = zipfile.ZIP_DEFLATED
                entry.create_system = 3  # Unix, so that Linux keeps the permissions.
                entry.external_attr = (0o100755 if path == target else 0o100644) << 16
                archive.writestr(entry, path.read_bytes())
        print(f"{package}: {size([package])}, or {size(folder.iterdir())} unpacked.")


def size(paths):
    return f"{sum(path.stat().st_size for path in paths) / 1e6:.1f} MB"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("targets", nargs="*", metavar="web|windows|linux")
    add_godot_option(parser)
    args = parser.parse_args()
    targets = args.targets or ["web", "windows", "linux"]
    if unknown := set(targets) - {"web", "windows", "linux"}:
        parser.error(f"unknown: {', '.join(unknown)}")
    if not args.godot:
        print("Godot was not found. Set GODOT or use --godot.", file=sys.stderr)
        return 2
    prepare(args.godot)
    for target in targets:
        build_web(args.godot) if target == "web" else build_desktop(args.godot, target)
    return 0


if __name__ == "__main__":
    sys.exit(main())
