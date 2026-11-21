#!/usr/bin/env python3
"""observe.py CURL - run a few `curl -r ARG` commands against a local recording server and print a transcript:
for each command the Range header the server received (or "(none)"), the standard error text, and the exit status.
This is how an analyst turns the running program into *observations* (Chapter 29). The server is on 127.0.0.1:18521."""
import socket
import subprocess
import sys
import threading

PORT = 18521
CASES = ["0-9", "5-", "-7", "0-4,10-14", "5", "abc", "9-0", "1-2-3", ""]


def serve(listener, seen):
    while True:
        conn, _ = listener.accept()
        data = b""
        while b"\r\n\r\n" not in data:
            chunk = conn.recv(4096)
            if not chunk:
                break
            data += chunk
        seen.append(data.decode("latin-1"))
        conn.sendall(b"HTTP/1.0 200 OK\r\nContent-Length: 0\r\n\r\n")
        conn.close()


def main(argv):
    curl = argv[0]
    listener = socket.socket()
    listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    listener.bind(("127.0.0.1", PORT))
    listener.listen(5)
    seen = []
    threading.Thread(target=serve, args=(listener, seen), daemon=True).start()
    for arg in CASES:
        before = len(seen)
        p = subprocess.run([curl, "-s", "-S", "-r", arg, f"http://127.0.0.1:{PORT}/x"], capture_output=True, text=True, timeout=30)
        header = "(none)"
        if len(seen) > before:
            lines = [l for l in seen[-1].split("\r\n") if l.lower().startswith("range:")]
            header = lines[0] if lines else "(none)"
        print(f"$ curl -r {arg!r} URL")
        print(f"  header : {header}")
        if p.stderr.strip():
            for l in p.stderr.strip().split("\n"):
                print(f"  stderr : {l}")
        print(f"  status : {p.returncode}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
