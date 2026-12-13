"""Build the apps ready to use. Needs Python 3.10 and the .NET 10 SDK, and wasm-tools for the browser version.

    python prototypes/avalonia/build.py web       the player app for a browser, in out/web
    python prototypes/avalonia/build.py windows   the editor and player for Windows, in out/windows
    python prototypes/avalonia/build.py linux     the same for Linux, in out/linux
"""
import argparse
import hashlib
import json
import shutil

from dotnet_tools import HERE, find_dotnet, run

OUT = HERE / "out"


def build_web(dotnet):
    """Publish, leave out what no browser needs, and list the rest for the service worker."""
    shutil.rmtree(OUT / "publish", ignore_errors=True)  # File names change with their content, so old ones would stay.
    run("Browser player", dotnet, "publish", "src/Prometheus.Player.Browser", "-c", "Release",
        "-o", OUT / "publish/web", "--nologo", "-v", "quiet")
    web = OUT / "web"
    shutil.rmtree(web, ignore_errors=True)
    # avalonia-sw.js would be a second service worker. The app registers its own instead.
    shutil.copytree(OUT / "publish/web/wwwroot", web, ignore=shutil.ignore_patterns("*.map*", "avalonia-sw.js*"))

    files = sorted(p for p in web.rglob("*") if p.is_file())
    kept = [p for p in files if p.suffix not in (".br", ".gz") and p.name != "service-worker.js"]
    version = hashlib.sha256()
    for file in kept:
        version.update(file.read_bytes())
    listing = {"version": version.hexdigest()[:16], "files": [p.relative_to(web).as_posix() for p in kept]}
    (web / "offline-files.js").write_text(f"self.offline = {json.dumps(listing, indent=1)};\n", encoding="utf-8")

    def size(suffix):
        return sum(q.stat().st_size if (q := p.with_name(p.name + suffix)).exists() else p.stat().st_size for p in kept) / 1e6
    print(f"{web}: {len(kept)} files, {size(''):.1f} MB, or {size('.gz'):.1f} MB with gzip and {size('.br'):.1f} MB with Brotli.")
    print("Serve it with: python prototypes/avalonia/serve.py")


def build_desktop(dotnet, system):
    """One file for each app that needs no .NET installed, with the licences beside it, in one archive."""
    folder = OUT / system / f"prometheus-{system}-x64"
    shutil.rmtree(OUT / system, ignore_errors=True)
    runtime = {"windows": "win-x64", "linux": "linux-x64"}[system]
    for project in ("Prometheus.Editor", "Prometheus.Player.Desktop"):
        run(f"{project} for {system}", dotnet, "publish", f"src/{project}", "-c", "Release", "-r", runtime,
            "--self-contained", "-p:PublishSingleFile=true", "-p:IncludeNativeLibrariesForSelfExtract=true",
            "-p:DebugType=none", "-o", folder, "--nologo", "-v", "quiet")
    archive = shutil.make_archive(str(folder), "zip" if system == "windows" else "gztar", folder.parent, folder.name)
    print()
    for file in [*sorted(folder.iterdir()), folder.parent / archive]:
        print(f"{file.stat().st_size / 1e6:7.1f} MB  {file}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("target", choices=["web", "windows", "linux"])
    target = parser.parse_args().target
    if target == "web":
        build_web(find_dotnet())
    else:
        build_desktop(find_dotnet(), target)


if __name__ == "__main__":
    main()
