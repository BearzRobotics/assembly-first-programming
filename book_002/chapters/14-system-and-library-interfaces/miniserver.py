#!/usr/bin/env python3
"""miniserver.py PORT DIRECTORY - a tiny web server for 127.0.0.1, for the chapter's experiments.

It exists instead of `python3 -m http.server` for one reason: it sends each response in ONE piece, so that the number of
`recvfrom` calls a client makes does not depend on timing. Its response has no `Date:` header, so the bytes are the same every time.
GET only; a missing file is a 404."""
import os
import socket
import sys
import threading


def serve(conn, root):
    data = b""
    while b"\r\n\r\n" not in data:
        chunk = conn.recv(4096)
        if not chunk:
            conn.close()
            return
        data += chunk
    path = data.split(b" ", 2)[1].decode().lstrip("/")
    full = os.path.join(root, path)
    if path and os.path.isfile(full):
        body, status = open(full, "rb").read(), "200 OK"
    else:
        body, status = b"not found\n", "404 Not Found"
    head = f"HTTP/1.0 {status}\r\nServer: miniserver\r\nContent-Type: text/plain\r\nContent-Length: {len(body)}\r\n\r\n"
    conn.sendall(head.encode() + body)
    conn.close()


def main(port, root):
    srv = socket.socket()
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("127.0.0.1", port))
    srv.listen(8)
    while True:
        conn, _ = srv.accept()
        threading.Thread(target=serve, args=(conn, root), daemon=True).start()


if __name__ == "__main__":
    main(int(sys.argv[1]), sys.argv[2])
