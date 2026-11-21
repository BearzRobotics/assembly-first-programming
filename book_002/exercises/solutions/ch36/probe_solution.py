#!/usr/bin/env python3
"""probe.py PORT USER STEP [STEP ...] - talk to a QTP server by hand, for exercises 4 to 7 (standard library only).
Connects to 127.0.0.1:PORT, reads the greeting, sends AUTH (the digest comes from digest() below: YOU write it in exercise 3), then sends every STEP
(Python-style escapes: '\\n' is a newline, '\\x00' a NUL byte) and prints the greeting and every byte received, as Python bytes, until the server closes or is quiet for half a second.
  probe.py 18511 guest 'PUT jobs 5\\nhello' 'GET jobs\\n' 'QUIT\\n'
  probe.py 18511 guest --noauth 'GET jobs\\n'        (skip AUTH: to see what the server says to a client that has not logged in)
The secret is read from out/lab/qtp.secret."""
import os, socket, sys

SECRET = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "36-project-undocumented-protocol", "out", "lab", "qtp.secret")).readline().rstrip("\r\n")


def digest(nonce, secret):
    import zlib
    return "%08x" % zlib.crc32(f"{nonce}:{secret}".encode())


def main(argv):
    noauth = "--noauth" in argv
    argv = [a for a in argv if a != "--noauth"]
    if len(argv) < 2:
        sys.exit(__doc__)
    port, user, steps = int(argv[0]), argv[1], [a.encode("latin1").decode("unicode_escape").encode("latin1") for a in argv[2:]]
    s = socket.create_connection(("127.0.0.1", port))
    s.settimeout(3)
    buf = b""
    while b"\n" not in buf:
        buf += s.recv(100)
    greeting, rest = buf.split(b"\n", 1)
    print("greeting:", greeting)
    got = rest
    if not noauth:
        steps.insert(0, f"AUTH {user} {digest(greeting.split()[1].decode(), SECRET)}\n".encode())
    try:
        for st in steps:
            s.sendall(st)
        s.settimeout(0.5)
        while True:
            c = s.recv(4096)
            if not c:
                print("(the server closed the connection)")
                break
            got += c
    except socket.timeout:
        pass
    print("received:", got)


main(sys.argv[1:])
