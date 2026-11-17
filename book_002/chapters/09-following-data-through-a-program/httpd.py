#!/usr/bin/env python3
"""httpd.py PORT DIR - a throwaway HTTP server for the labs: serves the files of DIR on 127.0.0.1:PORT and prints, on standard
output, the request line and the headers of every request it receives (this is how the labs see what curl put on the wire)."""
import http.server, os, sys, functools

port, directory = int(sys.argv[1]), sys.argv[2]


class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_GET(self):
        print("REQUEST", self.requestline, flush=True)
        for k, v in self.headers.items():
            print("HEADER", f"{k}: {v}", flush=True)
        super().do_GET()


class Server(http.server.ThreadingHTTPServer):
    allow_reuse_address = True


Server(("127.0.0.1", port), functools.partial(Handler, directory=directory)).serve_forever()
