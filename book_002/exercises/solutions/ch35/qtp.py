#!/usr/bin/env python3
"""qtp.py - an independent implementation of QTP/1 (client and server), written from spec.md only (Chapter 35, reference solution).
   qtp.py server PORT SECRETFILE        serve connections one after another on 127.0.0.1 (prints 'ready')
   qtp.py client PORT USER SECRETFILE SCRIPTFILE   the same script language as the original client (put/get/len/purge/raw)
The server takes its queue limits, error texts and connection counter from the specification, not from any program."""
import socket
import sys
import zlib

MAX_MSG, DEPTH, MAX_QUEUES, LINE_CAP = 256, 16, 8, 160


def digest(nonce: str, secret: str) -> str:
    return "%08x" % zlib.crc32(f"{nonce}:{secret}".encode())


def good_name(s: str) -> bool:
    return 1 <= len(s) <= 8 and all(c in "abcdefghijklmnopqrstuvwxyz0123456789" for c in s)


def atoi(s: str) -> int:
    """the C library's atoi, as far as the spec needs it: optional sign, leading digits, else 0"""
    i, sign = 0, 1
    if s[:1] in "+-" and s[:1]:
        sign = -1 if s[0] == "-" else 1
        i = 1
    j = i
    while j < len(s) and s[j].isdigit():
        j += 1
    return sign * int(s[i:j]) if j > i else 0


class Conn:
    def __init__(self, sock):
        self.s, self.buf = sock, b""

    def read_exact(self, n):
        while len(self.buf) < n:
            c = self.s.recv(4096)
            if not c:
                return None
            self.buf += c
        d, self.buf = self.buf[:n], self.buf[n:]
        return d

    def read_line(self, cap=None):
        """one line without the newline; None when closed; False when it has cap or more characters without a newline"""
        while True:
            i = self.buf.find(b"\n")
            if i >= 0 and (cap is None or i < cap):
                d, self.buf = self.buf[:i], self.buf[i + 1:]
                return d.decode("latin1")
            if cap is not None and len(self.buf) >= cap:
                return False
            c = self.s.recv(4096)
            if not c:
                return None
            self.buf += c


# ------------------------------------------------------------------ client
def client(port, user, secret, script, out=print):
    c = Conn(socket.create_connection(("127.0.0.1", port)))
    g = c.read_line()
    if g is None or not g.startswith("QTP/1 "):
        out("not a QTP/1 server")
        return 1
    nonce = g.split()[1]
    c.s.sendall(f"AUTH {user} {digest(nonce, secret)}\n".encode())
    r = c.read_line()
    out(f"auth: {r}")
    if not r.startswith("OK"):
        return 1
    for s in script:
        s = s.rstrip("\r\n")
        parts = s.split(" ", 2)
        op = parts[0]
        q = parts[1] if len(parts) > 1 else ""
        if op == "put" and len(parts) > 2:
            text = parts[2].encode()
            c.s.sendall(f"PUT {q} {len(text)}\n".encode() + text)
            out(f"put {q}: {c.read_line()}")
        elif op == "get":
            c.s.sendall(f"GET {q}\n".encode())
            r = c.read_line()
            if r.startswith("MSG "):
                _, mid, ln = r.split()
                d = c.read_exact(int(ln) + 1)
                out(f'get {q}: #{mid} "{d[:-1].decode()}"')
            else:
                out(f"get {q}: {r}")
        elif op in ("len", "purge"):
            c.s.sendall(f"{op.upper()} {q}\n".encode())
            out(f"{op} {q}: {c.read_line()}")
        elif op == "raw":
            c.s.sendall((s[4:] + "\n").encode())
            out(f"raw: {c.read_line()}")
    c.s.sendall(b"QUIT\n")
    out(f"quit: {c.read_line()}")
    return 0


# ------------------------------------------------------------------ server
def serve_one(sock, conn_no, secret):
    c = Conn(sock)
    queues = {}          # name -> list of (id, bytes), in creation order of names (dict keeps it)
    nxt = 1000
    nonce = "%08x" % (0xC0DE0000 + 0x101 * conn_no)
    user, authed = "", False

    def say(t):
        sock.sendall(t if isinstance(t, bytes) else t.encode())
    say(f"QTP/1 {nonce}\n")
    while True:
        line = c.read_line(LINE_CAP)
        if line is False:
            say("ERR 1 line too long\n")
            return
        if line is None:
            return
        w = line.split()
        cmd, a, b = (w + ["", "", ""])[:3]
        k = min(len(w), 3)
        if k < 1:
            say("ERR 1 unknown command\n")
            continue
        if cmd == "AUTH":
            if k == 3 and len(a) < 32 and b == digest(nonce, secret):
                authed, user = True, a
                say(f"OK welcome {a}\n")
                continue
            say("ERR 2 bad digest\n")
            return
        if cmd == "QUIT":
            say("BYE\n")
            return
        if not authed:
            say("ERR 2 auth required\n")
            continue
        if cmd == "PUT" and k == 3:
            n = atoi(b)
            if n < 0 or n > MAX_MSG:
                say("ERR 3 too big\n")
                return
            data = c.read_exact(n)
            if data is None:
                return
            if not good_name(a):
                say("ERR 1 bad name\n")
                continue
            q = queues.get(a)
            if q is None and len(queues) < MAX_QUEUES:
                q = queues[a] = []
            if q is None or len(q) >= DEPTH:
                say("ERR 6 queue full\n")
                continue
            q.append((nxt, data))
            say(f"OK {nxt}\n")
            nxt += 1
        elif cmd == "GET" and k == 2:
            q = queues.get(a) if good_name(a) else None
            if not q:
                say("EMPTY\n")
                continue
            mid, d = q.pop(0)
            say(f"MSG {mid} {len(d)}\n".encode() + d + b"\n")
        elif cmd == "LEN" and k == 2:
            say(f"LEN {len(queues.get(a, [])) if good_name(a) else 0}\n")
        elif cmd == "PURGE" and k == 2:
            if user != "admin":
                say("ERR 5 forbidden\n")
                continue
            q = queues.get(a) if good_name(a) else None
            say(f"OK {len(q) if q else 0}\n")
            if q:
                q.clear()
        else:
            say("ERR 1 unknown command\n")


def server(port, secretfile):
    secret = open(secretfile).readline().rstrip("\r\n")
    srv = socket.socket()
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("127.0.0.1", port))
    srv.listen(4)
    print("ready", flush=True)
    n = 0
    while True:
        s, _ = srv.accept()
        try:
            serve_one(s, n, secret)
        except OSError:
            pass
        finally:
            s.close()
        n += 1


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "server":
        server(int(sys.argv[2]), sys.argv[3])
    elif len(sys.argv) == 6 and sys.argv[1] == "client":
        sys.exit(client(int(sys.argv[2]), sys.argv[3], open(sys.argv[4]).readline().rstrip("\r\n"), open(sys.argv[5]).readlines()))
    else:
        sys.exit(__doc__)
