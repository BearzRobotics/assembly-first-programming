#!/usr/bin/env python3
"""kvpclient.py PORT COMMAND...  /  kvpclient.py udp PORT - an independent client for KVP, written from kvp.py only (never from kvc.c).
It prints exactly what kvc prints, so the two can be compared byte for byte."""
import socket
import struct
import sys

import kvp


def main(argv):
    if argv[0] == "udp":
        u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        u.settimeout(5)
        u.sendto(b"KVP?", ("127.0.0.1", int(argv[1])))
        sys.stdout.write(u.recvfrom(64)[0].decode())
        return 0
    s = socket.create_connection(("127.0.0.1", int(argv[0])))
    seq = 0

    def ask(t, payload=b""):
        nonlocal seq
        seq = (seq + 1) & 0xFF
        s.sendall(kvp.encode(t, seq, payload))
        head = b""
        while len(head) < 4:
            head += s.recv(4 - len(head))
        n = struct.unpack(">H", head[2:])[0]
        rest = b""
        while len(rest) < n + 1:
            rest += s.recv(n + 1 - len(rest))
        (rt, rseq, body), = kvp.frames(head + rest)
        return rt, body

    t, body = ask(0x01, b"KVP\x01kvc")
    sid, mx = struct.unpack(">IH", body)
    print(f"session {sid:08x}, max value {mx}")
    for cmd in argv[1:]:
        verb, _, arg = cmd.partition(" ")
        if verb == "set":
            key, _, value = arg.partition(" ")
            t, body = ask(0x02, bytes([len(key)]) + key.encode() + value.encode())
        elif verb == "get":
            t, body = ask(0x03, arg.encode())
        elif verb == "del":
            t, body = ask(0x04, arg.encode())
        elif verb == "list":
            t, body = ask(0x05)
        elif verb == "raw":
            t, body = ask(0x77)
        else:
            print(f"kvpclient: unknown command {cmd}", file=sys.stderr)
            continue
        if t == 0x80:
            print("ok")
        elif t == 0x82:
            print("value: " + body.decode())
        elif t == 0x83:
            print("not found")
        elif t == 0x84:
            print("keys %d:%s" % (struct.unpack(">H", body[:2])[0], "".join(" " + k for k in listing(body))))
        elif t == 0x8F:
            print(f"error {body[0]}: {body[1:].decode()}")
        else:
            print(f"?? {t:02x}")
    ask(0x0F)
    s.close()
    return 0


def listing(body):
    count, pos, keys = struct.unpack(">H", body[:2])[0], 2, []
    for _ in range(count):
        keys.append(body[pos + 1:pos + 1 + body[pos]].decode())
        pos += 1 + body[pos]
    return keys


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
