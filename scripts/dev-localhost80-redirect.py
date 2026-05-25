#!/usr/bin/env python3
"""
Dev-only redirect on port 80 for PayChangu browser returns.

PayChangu rewrites http://localhost:8001/... and http://localhost:3000/...
to http://localhost/... (port 80). Without a listener on :80, Chrome shows
"Check your Internet connection".

Usage (requires sudo on macOS/Linux for port 80):
  sudo python3 scripts/dev-localhost80-redirect.py

Keep backend (:8001) and frontend (:3000) running in other terminals.
"""
from http.server import HTTPServer, BaseHTTPRequestHandler

API = "http://127.0.0.1:8001"
SPA = "http://127.0.0.1:3000"


class RedirectHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path or "/"
        if path.startswith("/api/"):
            target = f"{API}{path}"
        else:
            target = f"{SPA}{path}"
        self.send_response(302)
        self.send_header("Location", target)
        self.send_header("Cache-Control", "no-store")
        self.end_headers()

    def do_HEAD(self):
        self.do_GET()

    def log_message(self, fmt, *args):
        print(f"[localhost:80] {fmt % args}")


if __name__ == "__main__":
    print("PayChangu localhost redirect proxy")
    print("  /api/*  ->", API)
    print("  /*      ->", SPA)
    print("Press Ctrl+C to stop.\n")
    HTTPServer(("127.0.0.1", 80), RedirectHandler).serve_forever()
