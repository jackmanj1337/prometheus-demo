"""Build, serve and check the browser version of the player app.

Usage:
  python prototypes/flutter/browser.py build [--dart PATH]
  python prototypes/flutter/browser.py serve [--port 8080] [--network]
  python prototypes/flutter/browser.py check [--dart PATH] [--browser PATH] [--show]
  python prototypes/flutter/browser.py measure [--dart PATH] [--browser PATH]

Dart is found as in check.py, with Flutter beside it. --browser, or the BROWSER
variable, names Chrome or Edge when it is not in a usual place. --show opens its
window. --network lets other devices on your network connect. Standard library
only.
"""
import argparse
import functools
import gzip
import hashlib
import http.server
import json
import os
import shutil
import statistics
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

from check import HERE, MILESTONE, ROOT, find_tools, read_logs, run

PLAYER = HERE / "player"
SITE = PLAYER / "build" / "web"
CHECKED = PLAYER / "build" / "browser-check"
# Other drawing engines, debugging files and Flutter's retired service worker.
UNUSED = [
    ".last_build_id", "flutter.js", "flutter.js.map", "flutter_service_worker.js",
    "precache_manifest.json", "canvaskit/**/*.symbols", "canvaskit/skwasm*",
    "canvaskit/wimp*", "canvaskit/chromium", "canvaskit/webparagraph",
]
# Served, but not needed to play.
ONLINE_ONLY = ("assets/NOTICES", "service_worker.js", "version.json")


def build(dart):
    _, flutter = find_tools(dart)
    shutil.rmtree(SITE, ignore_errors=True)
    command = [
        flutter, "build", "web", "--release", "--no-web-resources-cdn",
        "--web-content-hash", "--no-wasm-dry-run",
    ]
    if code := subprocess.run(command, cwd=PLAYER).returncode:
        sys.exit(f"FAILED: the browser build (exit code {code})")
    for pattern in UNUSED:
        for path in list(SITE.glob(pattern)):
            shutil.rmtree(path) if path.is_dir() else path.unlink()

    files = {
        path.relative_to(SITE).as_posix(): path.read_bytes()
        for path in sorted(SITE.rglob("*")) if path.is_file()
    }
    offline = {name: data for name, data in files.items() if not name.startswith(ONLINE_ONLY)}
    fingerprint = hashlib.sha256()
    for name, data in offline.items():
        fingerprint.update(f"{name} {len(data)} ".encode() + data)
    listed = ["./" if name == "index.html" else name for name in offline]
    worker = SITE / "service_worker.js"
    text = worker.read_text(encoding="utf-8")
    for old, new in [
        ("const VERSION = 'development';", f"const VERSION = '{fingerprint.hexdigest()[:16]}';"),
        ("const FILES = [];", f"const FILES = {json.dumps(listed)};"),
    ]:
        if text.count(old) != 1:
            sys.exit(f"FAILED: service_worker.js has no line {old}")
        text = text.replace(old, new)
    worker.write_text(text, encoding="utf-8", newline="\n")

    plain = sum(map(len, offline.values()))
    packed = sum(len(gzip.compress(data, 9)) for data in offline.values())
    print(f"\nBuilt {SITE}")
    print(f"Download to play: {plain / 1e6:.1f} MB, or {packed / 1e6:.1f} MB when the server compresses with gzip.")


class Handler(http.server.SimpleHTTPRequestHandler):
    # Windows can list other types for these, and browsers refuse them then.
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".js": "text/javascript", ".json": "application/json",
        ".wasm": "application/wasm", ".html": "text/html",
    }

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, *_):
        pass


def open_server(host="127.0.0.1", port=0):
    if not (SITE / "index.html").exists():
        sys.exit("Nothing is built yet. Run: python prototypes/flutter/browser.py build")
    handler = functools.partial(Handler, directory=str(SITE))
    return http.server.ThreadingHTTPServer((host, port), handler)


def serve(port, network):
    with open_server("0.0.0.0" if network else "127.0.0.1", port) as server:
        print(f"Open http://localhost:{port}/ and press Ctrl+C here to stop.")
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


def find_browser(chosen):
    usual = [
        "google-chrome", "google-chrome-stable", "chromium", "microsoft-edge",
        *(
            Path(os.environ[folder]) / program
            for folder in ("ProgramFiles", "ProgramFiles(x86)", "LocalAppData") if folder in os.environ
            for program in ("Google/Chrome/Application/chrome.exe", "Microsoft/Edge/Application/msedge.exe")
        ),
    ]
    for candidate in [chosen] if chosen else usual:
        if found := shutil.which(str(candidate)):
            return found
    sys.exit("Chrome or Edge was not found. Pass --browser PATH.")


def check(dart, browser, is_shown):
    """Play in a real browser, then again with the server stopped."""
    dart, flutter = find_tools(dart)
    browser = find_browser(browser)
    shutil.rmtree(CHECKED, ignore_errors=True)
    CHECKED.mkdir(parents=True)
    run("Packages", flutter, "pub", "get", "--enforce-lockfile", cwd=PLAYER)
    run("Rules for the browser", dart, "compile", "js", "-O2", "-o", CHECKED / "rules.js", "tool/logs_in_browser.dart", cwd=PLAYER)

    server = open_server()
    threading.Thread(target=server.serve_forever, daemon=True).start()
    address = f"http://localhost:{server.server_port}/"
    # Browsers can hold on to a file or two for a moment after they close.
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as profile:
        for phase in ("online", "offline"):
            if phase == "offline":
                server.shutdown()
                server.server_close()
            run(
                f"In the browser, {phase}", dart, "run", "tool/browser_check.dart", phase, address,
                browser, profile, CHECKED, MILESTONE, "shown" if is_shown else "hidden", cwd=PLAYER,
            )

    shared = ROOT / "tools" / "demo.py"
    run("Logs from the rules in the browser", sys.executable, shared, "compare", CHECKED / "rules", cwd=ROOT)
    played = read_logs(CHECKED / "app")
    battles = [played.pop(name) for name in list(played) if name.startswith("FULL-")]
    if len(battles) != 11 or any(battle != played["FULL_win_from_start.json"] for battle in battles):
        sys.exit("FAILED: the full battle differs between kinds of input, sizes, skins or offline")
    # The app cannot give the illegal commands that two scripts need.
    merged = CHECKED / "merged"
    shutil.copytree(CHECKED / "rules", merged)
    for name, log in played.items():
        (merged / name).write_bytes(log)
    run("Logs saved by the app in the browser", sys.executable, shared, "compare", merged, cwd=ROOT)
    print(f"{len(played)} of these came from the app, and {len(battles)} more full battles were identical.")
    print(f"Pictures: {CHECKED / 'pictures'}")


def measure(dart, browser):
    """Start five times with an empty profile, from a server on this computer."""
    from package import STARTS, memory_of

    dart, _ = find_tools(dart)
    browser = find_browser(browser)
    CHECKED.mkdir(parents=True, exist_ok=True)
    server = open_server()
    threading.Thread(target=server.serve_forever, daemon=True).start()
    results = []
    for _ in range(STARTS):
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as profile:
            command = [
                dart, "run", "tool/browser_check.dart", "measure",
                f"http://localhost:{server.server_port}/", browser, profile, CHECKED, MILESTONE, "hidden",
            ]
            with subprocess.Popen(
                [str(part) for part in command], cwd=PLAYER, text=True,
                stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            ) as process:
                found = next((json.loads(line) for line in process.stdout if line.startswith("{")), None)
                if not found:
                    sys.exit("FAILED: the browser gave no measurements")
                results.append((found["fresh"], found["stored"], *memory_of(found["pids"])))
                process.stdin.write("\n")
    server.shutdown()
    fresh, stored, private, whole = (statistics.median(values) for values in zip(*results))
    print(f"First frame after {fresh:.0f} ms the first time, {stored:.0f} ms from the browser's own store")
    print(f"The whole browser: {private:.0f} MB private, {whole:.0f} MB with shared, with a battle open")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("build", "serve", "check", "measure"):
        command = commands.add_parser(name)
        if name == "serve":
            command.add_argument("--port", type=int, default=8080)
            command.add_argument("--network", action="store_true")
        else:
            command.add_argument("--dart", default=os.environ.get("DART") or "dart")
        if name in ("check", "measure"):
            command.add_argument("--browser", default=os.environ.get("BROWSER"))
        if name == "check":
            command.add_argument("--show", action="store_true")
    options = parser.parse_args()
    if options.command == "build":
        build(options.dart)
    elif options.command == "serve":
        serve(options.port, options.network)
    elif options.command == "check":
        check(options.dart, options.browser, options.show)
    else:
        measure(options.dart, options.browser)


if __name__ == "__main__":
    main()
