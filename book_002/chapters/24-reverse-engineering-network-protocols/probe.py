#!/usr/bin/env python3
"""probe.py SERVER PROBE - send hand-made bytes to a fresh KVP server and print what comes back, decoded. SERVER is a command
("./out/kvd", "python3 kvpserver.py"); it is started on 127.0.0.1:18403 and stopped afterwards. Probes:
  hello-first    a SET before any HELLO              bad-checksum   a GET whose last byte is wrong
  unknown-type   a request of type 0x77              bad-hello      a HELLO that says version 9
  bad-payload    a SET whose key length is too large  store-full    nine different keys
  bye-first      a BYE before any HELLO              pipelined      HELLO, SET and GET in ONE send
  seq-echo       a GET with seq 200                  too-long       a header that claims 2000 payload bytes
  keys-64        values of 64 and 65 bytes          udp-junk       a UDP datagram that is not 'KVP?' (waits 1 s)"""
import os
import shlex
import socket
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kvp

PORT = 18403
HELLO = kvp.encode(1, 1, b"KVP\x01probe")


def recv_all(s, wait=0.4):
    """Everything the server sends until it goes quiet for WAIT seconds or closes."""
    s.settimeout(wait)
    data = b""
    try:
        while True:
            chunk = s.recv(4096)
            if not chunk:
                return data, True
            data += chunk
    except socket.timeout:
        return data, False
    except ConnectionResetError:
        return data, True


def exchange(server, sends, udp=None):
    srv = subprocess.Popen(shlex.split(server) + [str(PORT)], stdout=subprocess.PIPE, text=True)
    srv.stdout.readline()
    out = []
    try:
        if udp is not None:
            u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            u.settimeout(1)
            u.sendto(udp, ("127.0.0.1", PORT))
            try:
                out.append(("udp reply", u.recvfrom(64)[0]))
            except socket.timeout:
                out.append(("udp reply", None))
            return out
        s = socket.create_connection(("127.0.0.1", PORT))
        for chunk in sends:
            s.sendall(chunk)
            data, closed = recv_all(s)
            out.append((chunk, data, closed))
        s.close()
    finally:
        srv.kill()
        srv.wait()
    return out


def batch(server, sends):
    """Send every request at once, close the sending side, and read the answers until the server closes: quick and repeatable.
    Returns the result in the shape show() takes (one entry with everything)."""
    srv = subprocess.Popen(shlex.split(server) + [str(PORT)], stdout=subprocess.PIPE, text=True)
    srv.stdout.readline()
    try:
        s = socket.create_connection(("127.0.0.1", PORT))
        s.sendall(b"".join(sends))
        s.shutdown(socket.SHUT_WR)
        data, closed = recv_all(s, wait=5)
        s.close()
    finally:
        srv.kill()
        srv.wait()
    return [(b"".join(sends), data, closed)]


def show(results):
    lines = []
    for r in results:
        if r[0] == "udp reply":
            lines.append("udp reply: " + ("(none within 1 s)" if r[1] is None else repr(r[1])))
            continue
        chunk, data, closed = r
        try:
            got = "; ".join(f"seq {s}: {kvp.describe(t, p)}" for t, s, p in kvp.frames(data)) or "(nothing)"
        except kvp.KvpError as e:
            got = f"?? {e}: {data!r}"
        lines.append(got + ("  [connection closed]" if closed else ""))
    return lines


def run(server, name):
    f = kvp.encode
    if name == "hello-first":
        return show(exchange(server, [f(2, 1, b"\x01kv")]))
    if name == "bad-checksum":
        bad = bytearray(f(3, 2, b"k")); bad[-1] ^= 0xFF
        return show(exchange(server, [HELLO, bytes(bad)]))
    if name == "unknown-type":
        return show(exchange(server, [HELLO, f(0x77, 2)]))
    if name == "bad-hello":
        return show(exchange(server, [f(1, 1, b"KVP\x09probe")]))
    if name == "bad-payload":
        return show(exchange(server, [HELLO, f(2, 2, b"\x09ab"), f(2, 3, b"\x00")]))
    if name == "store-full":
        return show(exchange(server, [HELLO] + [f(2, 2 + i, bytes([2]) + b"k%d" % i + b"v") for i in range(9)] + [f(2, 20, b"\x02k0w")]))
    if name == "bye-first":
        return show(exchange(server, [f(0x0F, 1)]))
    if name == "pipelined":
        return show(exchange(server, [HELLO + f(2, 2, b"\x01kv") + f(3, 3, b"k")]))
    if name == "seq-echo":
        return show(exchange(server, [HELLO, f(3, 200, b"k")]))
    if name == "too-long":
        return show(exchange(server, [HELLO, bytes([3, 2]) + (2000).to_bytes(2, "big") + b"x"]))
    if name == "keys-64":
        return show(exchange(server, [HELLO, f(2, 2, b"\x01k" + b"v" * 64), f(2, 3, b"\x01k" + b"v" * 65)]))
    if name == "udp-junk":
        return show(exchange(server, [], udp=b"hello?"))
    raise SystemExit("unknown probe " + name)


if __name__ == "__main__":
    print("\n".join(run(sys.argv[1], sys.argv[2])))
