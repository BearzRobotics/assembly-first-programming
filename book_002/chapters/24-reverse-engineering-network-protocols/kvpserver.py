#!/usr/bin/env python3
"""kvpserver.py PORT - an independent server for KVP, written from kvp.py only (never from kvd.c): the same behavior, one TCP session
then exit, and the UDP discovery answer. Prints 'ready' when it listens."""
import select
import socket
import struct
import sys

import kvp


def session(conn):
    store, hello = {}, False

    def reply(t, seq, payload=b""):
        conn.sendall(kvp.encode(t, seq, payload))

    def err(seq, code):
        reply(0x8F, seq, bytes([code]) + kvp.ERRORS[code].encode())

    def read(n):
        data = b""
        while len(data) < n:
            chunk = conn.recv(n - len(data))
            if not chunk:
                return None
            data += chunk
        return data

    while True:
        head = read(4)
        if head is None:
            return
        t, seq, n = struct.unpack(">BBH", head)
        if n > kvp.MAX_PAYLOAD:
            return
        rest = read(n + 1)
        if rest is None:
            return
        body = rest[:n]
        if kvp.checksum(head + body) != rest[n]:
            err(seq, 1)
            continue
        if t not in (0x01, 0x0F) and not hello:
            err(seq, 4)
            continue
        if t == 0x01:
            if n < 4 or body[:3] != b"KVP" or body[3] != 1:
                err(seq, 5)
                continue
            hello = True
            reply(0x81, seq, struct.pack(">IH", 0x1000, kvp.MAX_VALUE))
        elif t == 0x02:
            kl = body[0] if n else 0
            if n < 1 or 1 + kl > n or kl == 0:
                err(seq, 6)
                continue
            key, value = body[1:1 + kl], body[1 + kl:]
            if len(value) > kvp.MAX_VALUE:
                err(seq, 3)
                continue
            if key not in store and len(store) == kvp.MAX_KEYS:
                err(seq, 7)
                continue
            store[key] = value
            reply(0x80, seq)
        elif t == 0x03:
            if body in store:
                reply(0x82, seq, store[body])
            else:
                reply(0x83, seq)
        elif t == 0x04:
            if body in store:
                del store[body]
                reply(0x80, seq)
            else:
                reply(0x83, seq)
        elif t == 0x05:
            keys = sorted(store)
            reply(0x84, seq, struct.pack(">H", len(keys)) + b"".join(bytes([len(k)]) + k for k in keys))
        elif t == 0x0F:
            reply(0x80, seq)
            return
        else:
            err(seq, 2)


def main(port):
    tcp = socket.socket()
    tcp.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    tcp.bind(("127.0.0.1", port))
    tcp.listen(1)
    udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    udp.bind(("127.0.0.1", port))
    print("ready", flush=True)
    while True:
        ready, _, _ = select.select([tcp, udp], [], [])
        if udp in ready:
            data, addr = udp.recvfrom(64)
            if data == b"KVP?":
                udp.sendto(f"KVP1 tcp={port}\n".encode(), addr)
        if tcp in ready:
            conn, _ = tcp.accept()
            session(conn)
            conn.close()
            return


if __name__ == "__main__":
    main(int(sys.argv[1]))
