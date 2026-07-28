#!/usr/bin/env python3
"""
Serve kxnar.github.io and this vault's build from ONE origin, the way
GitHub Pages does.

Why this exists rather than `python -m http.server`:

  1. Same origin. The site's graph fetch()es the notes' content index.
     file:// blocks fetch outright, and a Quartz dev server on another
     localhost port is a different origin with no CORS headers, so neither
     can exercise the graph at all. Serving both from one port can.

  2. Extensionless URLs. Quartz 5 emits `probability.html`, and GitHub
     Pages resolves a request for `/probability` to it with a direct 200
     (verified against kxnar.github.io/about). Python's http.server does
     not, so every module link 404s locally while working in production —
     a harness that lies in exactly the direction you'd not notice.

Usage:

    python preview-with-site.py                     # defaults below
    python preview-with-site.py --port 8123
    python preview-with-site.py --site "C:\\path\\to\\kxnar.github.io"

Then open  http://localhost:8123/?notes=/notes#education

The `?notes=` parameter points the site's NOTES_BASE at the local build and
forces the notes gate on; see the comment beside NOTES_BASE in script.js.

Requires `notes/` inside the site directory to be a junction to this repo's
`public/`:

    New-Item -ItemType Junction -Path "<site>\\notes" -Target "<repo>\\public"
"""

import argparse
import functools
import http.server
import os
import socketserver
import sys

DEFAULT_SITE = (
    r"C:\Users\knara\OneDrive\Documents\CS Haskell\quant pet projects"
    r"\personal website\kxnar.github.io\kxnar.github.io"
)


class PagesHandler(http.server.SimpleHTTPRequestHandler):
    """SimpleHTTPRequestHandler plus GitHub Pages' extensionless lookup."""

    def translate_path(self, path):
        local = super().translate_path(path)

        # Only fill in for paths that don't already resolve. Anything that
        # exists is served exactly as-is, so this can never shadow a real file.
        if os.path.exists(local):
            return local

        # /foo -> /foo.html, which is what Pages does.
        if not path.rstrip("/").endswith(".html"):
            candidate = local.rstrip("/\\") + ".html"
            if os.path.isfile(candidate):
                return candidate

        # /foo -> /foo/index.html, for folder notes.
        candidate = os.path.join(local, "index.html")
        if os.path.isfile(candidate):
            return candidate

        return local

    def end_headers(self):
        # http.server sends no Cache-Control, so browsers apply heuristic
        # caching and a just-rebuilt file can be served stale for a few
        # seconds — long enough to conclude a fix didn't work. Say no.
        self.send_header("Cache-Control", "no-store, must-revalidate")
        super().end_headers()

    def log_message(self, fmt, *args):
        status = args[1] if len(args) > 1 else ""
        # 404s are the interesting ones here; keep them visible, mute the rest.
        if status.startswith(("4", "5")):
            sys.stderr.write("  %s %s\n" % (status, args[0]))


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--port", type=int, default=8123)
    ap.add_argument("--site", default=DEFAULT_SITE)
    args = ap.parse_args()

    site = os.path.abspath(args.site)
    if not os.path.isdir(site):
        sys.exit("site directory not found: %s" % site)

    notes = os.path.join(site, "notes")
    if not os.path.isdir(notes):
        print("WARNING: %s does not exist — the graph will 404." % notes)
        print("  New-Item -ItemType Junction -Path %r -Target %r\n"
              % (notes, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "public")))

    handler = functools.partial(PagesHandler, directory=site)

    # Threading, not plain TCPServer. A browser keeps its connection alive,
    # and a single-threaded server sits inside that one socket — every other
    # request (curl, a second tab, the graph's fetch) blocks until the tab is
    # closed. Learned the hard way.
    class Server(socketserver.ThreadingTCPServer):
        allow_reuse_address = True
        daemon_threads = True

    with Server(("127.0.0.1", args.port), handler) as httpd:
        print("serving %s" % site)
        print("open    http://localhost:%d/?notes=/notes#education" % args.port)
        print("ctrl-c to stop\n")
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
