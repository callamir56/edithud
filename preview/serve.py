#!/usr/bin/env python3
"""Serves the repository so preview/index.html can show the HUD in a browser.

    python3 preview/serve.py           # http://localhost:8000/preview/
    python3 preview/serve.py 9000      # another port
"""

import os
import sys
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8000


class Handler(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, *args):  # keep the terminal quiet
        pass


def main():
    handler = partial(Handler, directory=ROOT)
    with ThreadingHTTPServer(("0.0.0.0", PORT), handler) as httpd:
        print(f"HUD preview:  http://localhost:{PORT}/preview/", flush=True)
        httpd.serve_forever()


if __name__ == "__main__":
    main()
