#!/usr/bin/env python3
"""recproxy.py LISTEN_PORT UPSTREAM_PORT LOGFILE - a recording TCP proxy for 127.0.0.1.

tcpdump and tshark cannot capture on the loopback interface without special privileges. This does the part of a capture that
matters here: it sits between a client and a server, forwards every byte, and records each chunk and its direction.
The log has one line per message:  "C>S 88 b'GET /hello.txt HTTP/1.1\\r\\n...'"  (client to server)  or  "S>C ..." (server to client).
Consecutive chunks in the same direction are joined into one message, because how TCP splits a message is timing, not meaning.
It serves ONE connection and exits when either side closes."""
import socket
import sys
import threading
import time


def main(listen_port, upstream_port, logfile):
    srv = socket.socket()
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("127.0.0.1", listen_port))
    srv.listen(1)
    print("ready", flush=True)
    client, _ = srv.accept()
    up = socket.create_connection(("127.0.0.1", upstream_port))
    log = open(logfile, "w")
    lock = threading.Lock()
    cur = {"tag": None, "buf": b""}

    def flush():
        if cur["tag"] is not None:
            log.write(f"{cur['tag']} {len(cur['buf'])} {cur['buf']!r}\n")
            log.flush()
        cur["tag"], cur["buf"] = None, b""

    def pump(src, dst, tag):
        while True:
            data = src.recv(65536)
            if not data:
                break
            with lock:
                if cur["tag"] != tag:
                    flush()
                    cur["tag"] = tag
                cur["buf"] += data
            dst.sendall(data)
        try:
            dst.shutdown(socket.SHUT_WR)
        except OSError:
            pass

    a = threading.Thread(target=pump, args=(client, up, "C>S"))
    b = threading.Thread(target=pump, args=(up, client, "S>C"))
    a.start(); b.start(); a.join(); b.join()
    flush()
    log.close()


if __name__ == "__main__":
    main(int(sys.argv[1]), int(sys.argv[2]), sys.argv[3])
