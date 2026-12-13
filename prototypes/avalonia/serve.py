"""Serve the browser player from out/web, for this computer only. Run `build.py web` first.

    python prototypes/avalonia/serve.py [--port 8080] [--folder <folder>]
"""
import argparse
import http.server
import sys
from pathlib import Path

TYPES = {".js": "text/javascript", ".wasm": "application/wasm", ".webmanifest": "application/manifest+json",
         ".html": "text/html; charset=utf-8", ".css": "text/css", ".png": "image/png", ".json": "application/json"}


class Server(http.server.ThreadingHTTPServer):
    request_queue_size = 64  # A browser asks for many files at once.


class Handler(http.server.SimpleHTTPRequestHandler):
    """Adds the right types, and sends the smaller copy of a file that build.py keeps beside it."""
    protocol_version = "HTTP/1.1"
    extensions_map = TYPES

    def do_GET(self):
        self.encoding = None
        path = self.path.split("?")[0]
        file = Path(self.translate_path(path))
        if file.is_dir():
            path, file = path.rstrip("/") + "/index.html", file / "index.html"
        for name, suffix in (("br", ".br"), ("gzip", ".gz")):
            accepted = [part.split(";")[0].strip() for part in self.headers.get("Accept-Encoding", "").split(",")]
            if name in accepted and Path(str(file) + suffix).is_file():
                self.encoding, self.type = name, self.guess_type(str(file))
                path += suffix
                break
        self.path = path
        super().do_GET()

    def guess_type(self, path):
        return self.type if getattr(self, "encoding", None) and path.endswith((".br", ".gz")) else super().guess_type(path)

    def end_headers(self):
        if getattr(self, "encoding", None):
            self.send_header("Content-Encoding", self.encoding)
        self.send_header("Vary", "Accept-Encoding")
        self.send_header("Cache-Control", "no-cache")  # Ask each time, so that a new build is seen at once.
        super().end_headers()

    def log_message(self, *args):
        pass


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument("--folder", type=Path, default=Path(__file__).resolve().parent / "out/web")
    options = parser.parse_args()
    if not (options.folder / "index.html").is_file():
        sys.exit(f"There is nothing to serve in {options.folder}. Run build.py web first.")
    with Server(("127.0.0.1", options.port), lambda *a: Handler(*a, directory=options.folder)) as server:
        print(f"Open http://localhost:{server.server_port}/ in a browser. Ctrl+C stops it.", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
