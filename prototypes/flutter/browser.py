"""Build, serve and check the browser version of the player app.

Usage:
  python prototypes/flutter/browser.py build [--dart PATH]
  python prototypes/flutter/browser.py serve [--port 8080] [--network]
  python prototypes/flutter/browser.py check [--dart PATH] [--browser PATH]

Dart is found as in check.py, with Flutter beside it. --browser, or the BROWSER
variable, names Chrome or Edge when it is not in a usual place. --network lets
other devices on your network connect. Standard library only.
"""
import argparse
import functools
import gzip
import hashlib
import http.server
import json
import os
import shutil
import subprocess
import sys
import threading
from pathlib import Path

from check import HERE, MILESTONE, ROOT, find_tools

PLAYER = HERE / "player"
SITE = PLAYER / "build" / "web"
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


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("build", "serve", "check"):
        command = commands.add_parser(name)
        if name == "serve":
            command.add_argument("--port", type=int, default=8080)
            command.add_argument("--network", action="store_true")
        else:
            command.add_argument("--dart", default=os.environ.get("DART") or "dart")
        if name == "check":
            command.add_argument("--browser", default=os.environ.get("BROWSER"))
    options = parser.parse_args()
    if options.command == "build":
        build(options.dart)
    elif options.command == "serve":
        serve(options.port, options.network)


if __name__ == "__main__":
    main()
