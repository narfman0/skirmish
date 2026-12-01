#!/bin/bash
# Serves export/web/ on http://localhost:${PORT:-8060}/ with the MIME types a Godot web
# build needs (.wasm as application/wasm). The build uses the no-threads template, so it
# needs no cross-origin isolation headers; they are sent anyway, harmless, in case a
# threaded build is tried. POST /log appends a line to export/web-probe.log: the build
# reports its progress there when opened with ?probe=1 (see docs/client.md).
#   tools/web_serve.sh [port]
set -euo pipefail
cd "$(dirname "$0")/.."
PORT="${1:-${PORT:-8060}}"
[ -f export/web/index.html ] || { echo "no build: run tools/web_build.sh first" >&2; exit 1; }
exec python3 -I - "$PORT" "$PWD/export" <<'PY'
import http.server, sys, os, datetime
port = int(sys.argv[1]); root = sys.argv[2]
web = os.path.join(root, "web"); log = os.path.join(root, "web-probe.log")
class H(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm", ".pck": "application/octet-stream",
        ".js": "text/javascript", ".html": "text/html", ".png": "image/png", "": "application/octet-stream"}
    def __init__(self, *a, **k):
        super().__init__(*a, directory=web, **k)
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()
    def do_POST(self):
        if self.path != "/log":
            self.send_error(404); return
        n = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(min(n, 10000)).decode("utf-8", "replace")
        with open(log, "a") as f:
            f.write("%s %s\n" % (datetime.datetime.now().isoformat(timespec="seconds"), body))
        self.send_response(204); self.end_headers()
    def log_message(self, fmt, *args):
        sys.stderr.write("%s\n" % (fmt % args))
print("serving %s on http://localhost:%d/" % (web, port), flush=True)
http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
PY
