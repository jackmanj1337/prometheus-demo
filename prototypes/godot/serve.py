"""Serve the browser version: python serve.py [--port 8060]

Then open http://localhost:8060. Build it first with build.py web. Only this
computer can reach it, unless --host says otherwise.
"""
import argparse
import functools
import gzip
import http.server
import sys
from pathlib import Path

WEB = Path(__file__).resolve().parent / "out" / "web"
TYPES = {".wasm": "application/wasm", ".js": "text/javascript", ".webmanifest": "application/manifest+json", ".pck": "application/octet-stream"}


@functools.cache
def compressed(path, _modified):
    return gzip.compress(Path(path).read_bytes())


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = http.server.SimpleHTTPRequestHandler.extensions_map | TYPES
    protocol_version = "HTTP/1.1"
    # A browser opens spare connections. One that says nothing must not last for ever.
    timeout = 30

    def do_GET(self):
        path = Path(self.translate_path(self.path))
        # As a real host would: files that shrink are sent compressed.
        shrinks = path.suffix in (".wasm", ".js", ".pck")
        if not path.is_file() or not shrinks or "gzip" not in self.headers.get("Accept-Encoding", "") or "If-Modified-Since" in self.headers:
            return super().do_GET()
        data = compressed(str(path), path.stat().st_mtime)
        self.send_response(200)
        self.send_header("Content-Type", self.guess_type(path))
        self.send_header("Content-Encoding", "gzip")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Last-Modified", self.date_time_string(path.stat().st_mtime))
        self.end_headers()
        self.wfile.write(data)

    def end_headers(self):
        # Keep a copy, but ask each time whether it is still right.
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Vary", "Accept-Encoding")
        super().end_headers()

    def log_message(self, *_):
        pass


class Server(http.server.ThreadingHTTPServer):
    def handle_error(self, request, client_address):
        # Browsers drop connections whenever they like. Anything else is worth seeing.
        if not isinstance(sys.exc_info()[1], ConnectionError):
            super().handle_error(request, client_address)


def make_server(port, host="localhost"):
    if not (WEB / "index.html").exists():
        sys.exit("Nothing to serve yet. Run build.py web first.")
    return Server((host, port), functools.partial(Handler, directory=WEB))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--port", type=int, default=8060)
    parser.add_argument("--host", default="localhost", help="0.0.0.0 lets other devices on the network in")
    args = parser.parse_args()
    with make_server(args.port, args.host) as server:
        print(f"Serving http://localhost:{args.port}. Press Ctrl+C to stop.", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
