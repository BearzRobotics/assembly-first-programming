#!/usr/bin/env python3
"""check_ch36.py - test every rule of spec.md (R1, R2, ...) against the real server out/qtpd (stripped), test qtp.py against it
and the real client against qtp.py (interoperability matrix), compare both servers byte for byte on a list of probes, and check the
recording and the exercise answers. Run `make` in the chapter directory first. Ports 18511 (qtpd), 18512 (qtp.py server), 18513 (recording proxy)."""
import os, re, socket, subprocess, sys, time, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "36-project-undocumented-protocol")
sys.path.insert(0, HERE)
import qtp

failed = 0
seen = set()
SECRET = open(os.path.join(CH, "lab", "qtp.secret")).readline().strip()
SECRETFILE = os.path.join(CH, "out", "lab", "qtp.secret")
P_C, P_PY, P_PROXY = 18511, 18512, 18513
LAST_CLOSED = False


def claim(rid, ok, what, detail=""):
    global failed
    seen.add(rid)
    print(("pass  " if ok else "FAIL  ") + f"{rid}: {what}")
    if not ok:
        failed += 1
        print("      " + repr(detail)[:700])


def start(argv):
    p = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, cwd=CH, text=True)
    assert p.stdout.readline().strip() == "ready"
    return p


def stop(p):
    p.kill()
    p.wait()


def talk(port, steps, user="guest", auth=True, digest=None, linger=0.3):
    """connect, read the greeting, (AUTH), then send each step (bytes) and collect everything the server sends until it closes
    or stays quiet for `linger` seconds after the last step: returns (greeting, received bytes)"""
    s = socket.create_connection(("127.0.0.1", port))
    s.settimeout(3)
    buf = b""
    while b"\n" not in buf:
        buf += s.recv(100)
    greeting = buf.split(b"\n")[0].decode()
    nonce = greeting.split()[1]
    got = buf[len(greeting) + 1:]
    send = []
    if auth:
        send.append(f"AUTH {user} {digest or qtp.digest(nonce, SECRET)}\n".encode())
    send += steps
    global LAST_CLOSED
    LAST_CLOSED = False
    try:
        for st in send:
            s.sendall(st)
        s.settimeout(linger)
        while True:
            c = s.recv(4096)
            if not c:
                LAST_CLOSED = True
                break
            got += c
    except (socket.timeout, ConnectionError):
        pass
    s.close()
    return greeting, got


qtpd = start([os.path.join(CH, "out", "qtpd"), str(P_C), SECRETFILE])
# ---- R1, R2: greeting, counter nonce, one connection at a time
g = [talk(P_C, [b"QUIT\n"], auth=False)[0] for _ in range(3)]
claim("R2", g == ["QTP/1 c0de0000", "QTP/1 c0de0101", "QTP/1 c0de0202"], "nonce = 0xC0DE0000 + 0x101 x connection number (a fresh server counts from 0)", g)
a = socket.create_connection(("127.0.0.1", P_C)); a.settimeout(3); ga = a.recv(100)
b = socket.create_connection(("127.0.0.1", P_C)); b.settimeout(0.5)
try:
    quiet = b.recv(100) == b""      # b is queued: nothing arrives while a is open
    nodata = False
except socket.timeout:
    nodata = True
a.sendall(b"QUIT\n"); a.recv(100); a.close(); b.settimeout(3)
gb = b.recv(100); b.close()
claim("R1", nodata and ga.startswith(b"QTP/1 ") and gb.startswith(b"QTP/1 "), "the server speaks first, and serves one connection at a time (the second gets its greeting only when the first has closed)", (ga, gb, nodata))
stop(qtpd); qtpd = start([os.path.join(CH, "out", "qtpd"), str(P_C), SECRETFILE])    # a fresh server: nonce counter at 0
claim("R2", talk(P_C, [b"QUIT\n"], auth=False)[0] == "QTP/1 c0de0000", "the first connection of a fresh server gets c0de0000")

# ---- R3, R4, R15, R16
gr, r = talk(P_C, [b"QUIT\n"])
claim("R3", r == b"OK welcome guest\nBYE\n", "correct digest (CRC-32 of 'nonce:secret') -> OK welcome", r)
gr, r = talk(P_C, [b"PUT a 1\nx"], digest="00000000")
claim("R3", r == b"ERR 2 bad digest\n", "wrong digest -> ERR 2 bad digest and the connection closes (the PUT was never answered)", r)
nonce_next = "%08x" % (0xC0DE0000 + 0x101 * 3)
gr, r = talk(P_C, [], auth=False, linger=0.3)
s = socket.create_connection(("127.0.0.1", P_C)); s.settimeout(2); n = s.recv(100).split()[1].decode()
s.sendall(f"AUTH x {qtp.digest(n, SECRET).upper()}\n".encode()); r1 = s.recv(100); s.close()
s = socket.create_connection(("127.0.0.1", P_C)); s.settimeout(2); n = s.recv(100).split()[1].decode()
s.sendall(f"AUTH x {zlib.crc32((n + ':' + SECRET).encode()):08x}\nQUIT\n".encode()); time.sleep(0.2); r2 = s.recv(100); s.close()
claim("R3", r1 == b"ERR 2 bad digest\n" and r2 == b"OK welcome x\nBYE\n", "upper-case hex is refused; the digest is exactly zlib.crc32 of 'nonce:secret' in lowercase hex; any user name works", (r1, r2))
for bad in (b"AUTH onlyuser\n", b"AUTH\n"):
    gr, r = talk(P_C, [bad], auth=False)
    claim("R3", r == b"ERR 2 bad digest\n", f"{bad!r} -> bad digest, close", r)
gr, r = talk(P_C, [b"GET jobs\n", b"LEN jobs\n", b"PUT a 1\n", b"QUIT\n"], auth=False)
claim("R4", r == b"ERR 2 auth required\nERR 2 auth required\nERR 2 auth required\nBYE\n", "before AUTH: auth required (connection stays open), QUIT works", r)
gr, r = talk(P_C, [b"PUT jobs 1\nx", b"PURGE jobs\n", b"AUTH admin " + b"%s\n" % qtp.digest(f"{0xC0DE0000 + 0x101 * 0:08x}", SECRET).encode()])
claim("R15", r.startswith(b"OK welcome guest\nOK 1001\nERR 5 forbidden\nERR 2 bad digest\n") or r.startswith(b"OK welcome guest\nOK 1000\nERR 5 forbidden\nERR 2 bad digest\n"),
      "a failed second AUTH closes the connection (the digest of another connection's nonce is wrong)", r)
# the second AUTH with the right digest must be built from this connection's nonce: do it by hand
s = socket.create_connection(("127.0.0.1", P_C)); s.settimeout(2)
n = s.recv(100).split()[1].decode()
s.sendall(f"AUTH guest {qtp.digest(n, SECRET)}\nPUT jobs 1\nxPURGE jobs\nAUTH admin {qtp.digest(n, SECRET)}\nPURGE jobs\nQUIT\n".encode())
time.sleep(0.4); r = s.recv(4096); s.close()
claim("R15", r == b"OK welcome guest\nOK 1000\nERR 5 forbidden\nOK welcome admin\nOK 1\nBYE\n", "a second successful AUTH changes the user: guest is refused PURGE, admin is not", r)
claim("R16", re.match(rb"OK welcome guest\nOK 1000\nERR 5", r) is not None, "the user name 'admin' is taken on trust (same digest as 'guest')")
# replay of a recorded AUTH line on the next connection
s = socket.create_connection(("127.0.0.1", P_C)); s.settimeout(2); n1 = s.recv(100).split()[1].decode(); line1 = f"AUTH guest {qtp.digest(n1, SECRET)}\n".encode(); s.close()
s = socket.create_connection(("127.0.0.1", P_C)); s.settimeout(2); s.recv(100); s.sendall(line1); r = s.recv(100); s.close()
claim("R16", r == b"ERR 2 bad digest\n", "a recorded AUTH line cannot be replayed on the next connection (nonce differs); the nonce itself is predictable (R2)", r)

# ---- R5-R9, R14
gr, r = talk(P_C, [b"PUT jobs 5\nhello", b"PUT mail 2\nhi", b"PUT jobs 3\nabc", b"LEN jobs\n", b"LEN mail\n", b"LEN nothing\n", b"GET jobs\n", b"GET jobs\n", b"GET jobs\n", b"GET mail\n", b"GET mail\n", b"QUIT\n"])
claim("R5", r == (b"OK welcome guest\nOK 1000\nOK 1001\nOK 1002\nLEN 2\nLEN 1\nLEN 0\nMSG 1000 5\nhello\nMSG 1002 3\nabc\nEMPTY\nMSG 1001 2\nhi\nEMPTY\nBYE\n"),
      "PUT -> OK id (1000, 1001, ... across queues); LEN; GET returns the oldest first as MSG id n LF bytes LF; then EMPTY", r)
claim("R7", b"EMPTY\n" in r, "an empty queue answers EMPTY")
gr, r = talk(P_C, [b"GET nosuchq\n", b"GET BAD!\n", b"LEN BAD!\n", b"PUT BAD! 2\nxy", b"PUT ninechars 1\nx", b"PUT jobs 1\nz", b"QUIT\n"])
claim("R6", r == b"OK welcome guest\nEMPTY\nEMPTY\nLEN 0\nERR 1 bad name\nERR 1 bad name\nOK 1000\nBYE\n", "bad names: 'BAD!' and nine characters -> ERR 1 bad name with the payload consumed (the stream stays in step); GET/LEN on a bad name are EMPTY / LEN 0", r)
gr, r = talk(P_C, [b"PUT bin 5\na\nb\x00c", b"GET bin\n", b"QUIT\n"])
claim("R14", r == b"OK welcome guest\nOK 1000\nMSG 1000 5\na\nb\x00c\nBYE\n", "payload with LF and NUL comes back unchanged", r)
gr, r = talk("%d" % P_C if False else P_C, [b"PUT a 1\nx", b"PURGE a\n", b"QUIT\n"], user="admin")
claim("R9", r == b"OK welcome admin\nOK 1000\nOK 1\nBYE\n", "admin may PURGE: OK <number removed>", r)
gr, r = talk(P_C, [b"PUT a 1\nx", b"PURGE a\n", b"PURGE zz\n", b"QUIT\n"], user="guest")
claim("R9", r == b"OK welcome guest\nOK 1000\nERR 5 forbidden\nERR 5 forbidden\nBYE\n", "every other user: ERR 5 forbidden", r)
gr, r = talk(P_C, [b"PURGE zz\n", b"PURGE BAD!\n", b"QUIT\n"], user="admin")
claim("R9", r == b"OK welcome admin\nOK 0\nOK 0\nBYE\n", "PURGE of an unknown or badly named queue: OK 0", r)

gr, r = talk(P_C, [b"LEN jobs\n", b"PUT jobs 1\na", b"PUT jobs 1\nb", b"LEN jobs\n", b"GET jobs\n", b"LEN jobs\n", b"GET jobs\n", b"LEN jobs\n", b"QUIT\n"])
claim("R8", r == b"OK welcome guest\nLEN 0\nOK 1000\nOK 1001\nLEN 2\nMSG 1000 1\na\nLEN 1\nMSG 1001 1\nb\nLEN 0\nBYE\n", "LEN counts the stored messages (0 for an unknown queue and for an emptied one)", r)

# ---- R10, R11, R12, R13
gr, r = talk(P_C, [b"PUT a 256\n" + b"x" * 256, b"LEN a\n", b"QUIT\n"])
claim("R10", r == b"OK welcome guest\nOK 1000\nLEN 1\nBYE\n", "256 bytes fit", r)
gr, r = talk(P_C, [b"PUT a 257\n"])
claim("R10", r == b"OK welcome guest\nERR 3 too big\n" and LAST_CLOSED, "257 -> ERR 3 too big, answered from the header alone (no payload was sent), then the server closes", (r, LAST_CLOSED))
gr, r = talk(P_C, [b"PUT a -1\n"])
claim("R10", r == b"OK welcome guest\nERR 3 too big\n" and LAST_CLOSED, "a negative length is too big (and closes)", (r, LAST_CLOSED))
puts = b"".join(f"PUT q 1\n{i % 10}".encode() for i in range(17))
gr, r = talk(P_C, [puts, b"LEN q\n"])
claim("R10", r.endswith(b"OK 1015\nERR 6 queue full\nLEN 16\n") and r.count(b"OK 10") == 16, "a queue holds 16 messages: the 17th PUT -> ERR 6 queue full (connection stays open)", r[-60:])
puts = b"".join(f"PUT q{i} 1\nx".encode() for i in range(9))
gr, r = talk(P_C, [puts, b"PUT q0 1\ny", b"QUIT\n"])
claim("R10", r.endswith(b"OK 1007\nERR 6 queue full\nOK 1008\nBYE\n"), "at most 8 queues: the 9th new name -> ERR 6 queue full; an existing queue still accepts", r[-60:])
ok159 = b"FROB " + b"x" * 154          # 159 characters
gr, r = talk(P_C, [ok159 + b"\n", b"QUIT\n"])
claim("R11", r == b"OK welcome guest\nERR 1 unknown command\nBYE\n", "159 characters per line are accepted (judged as a command)", r)
gr, r = talk(P_C, [b"x" * 160])
claim("R11", r == b"OK welcome guest\nERR 1 line too long\n" and LAST_CLOSED, "160 characters without LF -> ERR 1 line too long and close", (r, LAST_CLOSED))
gr, r = talk(P_C, [b"PUT jobs abc\n", b"GET jobs\n", b"PUT jobs 3x\nabc", b"GET jobs\n", b"PUT jobs 3x\nabcde", b"GET jobs\n", b"QUIT\n"])
claim("R12", r == b"OK welcome guest\nOK 1000\nMSG 1000 0\n\nOK 1001\nMSG 1001 3\nabc\nOK 1002\nERR 1 unknown command\nBYE\n",
      "a non-numeric length counts as 0 (empty message); '3x' counts as 3 (with 2 bytes more, they are read as the start of the next command line)", r)
gr, r = talk(P_C, [b"GET\n", b"GET a b\n", b"PUT a\n", b"\n", b"get a\n", b"FROB\n", b"PUT jobs 1 extra\nx", b"QUIT\n"])
claim("R13", r == b"OK welcome guest\n" + b"ERR 1 unknown command\n" * 6 + b"OK 1000\nBYE\n"
      or r == b"OK welcome guest\n" + b"ERR 1 unknown command\n" * 5 + b"ERR 1 unknown command\nOK 1000\nBYE\n", "unknown word, wrong arity, empty line and lower case: ERR 1 unknown command; extra words after the third are ignored", r)
stop(qtpd)

# ---- the differential test: the same probes against the real server and qtp.py, byte for byte
PROBES = [
    [b"QUIT\n"],
    [b"PUT jobs 5\nhello", b"PUT mail 2\nhi", b"LEN jobs\n", b"GET jobs\n", b"GET jobs\n", b"QUIT\n"],
    [b"PUT a 257\n"],
    [b"PUT a -3\n"],
    [b"PUT bin 5\na\nb\x00c", b"GET bin\n", b"GET bin\n"],
    [b"x" * 160], [b"FROB " + b"x" * 154 + b"\n", b"QUIT\n"],
    [b"PUT jobs abc\n", b"GET jobs\n", b"PUT jobs 3x\nabcde", b"GET jobs\n", b"QUIT\n"],
    [b"GET\n", b"GET a b\n", b"PUT a\n", b"\n", b"get a\n", b"PUT jobs 1 extra\nx", b"LEN jobs\n"],
    [b"PUT BAD! 2\nxy", b"PUT ninechars 1\nx", b"GET BAD!\n", b"LEN BAD!\n", b"PURGE BAD!\n"],
    [b"".join(f"PUT q 1\n{i % 10}".encode() for i in range(18)), b"LEN q\n", b"PURGE q\n", b"QUIT\n"],
    [b"".join(f"PUT q{i} 1\nx".encode() for i in range(10)), b"PUT q0 1\ny", b"PURGE q3\n"],
]
def run_all(port):
    out = []
    for user in ("guest", "admin"):
        for pr in PROBES:
            out.append(talk(port, pr, user=user))
    out.append(talk(port, [b"GET a\n", b"QUIT\n"], auth=False))
    out.append(talk(port, [b"PUT a 1\nx"], digest="deadbeef"))
    out.append(talk(port, [b"AUTH nobody\n"], auth=False))
    return out
qtpd = start([os.path.join(CH, "out", "qtpd"), str(P_C), SECRETFILE]); real = run_all(P_C); stop(qtpd)
py = start([sys.executable, "-I", os.path.join(HERE, "qtp.py"), "server", str(P_PY), SECRETFILE]); mine = run_all(P_PY); stop(py)
diff = [(i, a, b) for i, (a, b) in enumerate(zip(real, mine)) if a != b]
claim("R17", real == mine and len(real) == 27, f"qtp.py's server answers {len(real)} probe sessions (two users) byte for byte like qtpd, greetings included", diff[:2])

# ---- the interoperability matrix: 2 clients x 2 servers, two scripts, two users
import io, contextlib
def run_client(kind, port, user, script):
    if kind == "c":
        return subprocess.run([os.path.join(CH, "out", "qtpc"), str(port), user, SECRETFILE, script], capture_output=True, text=True, timeout=30).stdout
    buf = []
    qtp.client(port, user, SECRET, open(script).readlines(), out=buf.append)
    return "\n".join(buf) + "\n"
res = {}
for sname, sargv, port in (("C", [os.path.join(CH, "out", "qtpd"), str(P_C), SECRETFILE], P_C), ("py", [sys.executable, "-I", os.path.join(HERE, "qtp.py"), "server", str(P_PY), SECRETFILE], P_PY)):
    srv = start(sargv)
    for cname in ("c", "py"):
        res[(cname, sname)] = [run_client(cname, port, u, os.path.join(CH, "out", "lab", f)) for f in ("session1.txt", "session2.txt") for u in ("guest", "admin")]
    stop(srv)
vals = list(res.values())
claim("R18", all(v == vals[0] for v in vals) and "purge jobs: OK 1" in vals[0][3] and "purge jobs: ERR 5 forbidden" in vals[0][2],
      "interoperability matrix: C client / qtp.py client x C server / qtp.py server give the same four transcripts", {k: v[0][:40] for k, v in res.items()})

# ---- the recording of the real client (what the chapter pins)
sys.path.insert(0, CH)
srv = start([os.path.join(CH, "out", "qtpd"), str(P_C), SECRETFILE])
px = subprocess.Popen([sys.executable, "-I", os.path.join(CH, "recproxy.py"), str(P_PROXY), str(P_C), "/tmp/ch35-rec.log"], stdout=subprocess.PIPE, text=True)
assert px.stdout.readline().strip() == "ready"
subprocess.run([os.path.join(CH, "out", "qtpc"), str(P_PROXY), "guest", SECRETFILE, os.path.join(CH, "out", "lab", "session1.txt")], capture_output=True, timeout=30)
px.wait(timeout=10); stop(srv)
rec = open("/tmp/ch35-rec.log").read().splitlines()
claim("R19", rec[0].startswith("S>C 15 b'QTP/1 c0de0000\\n'") and rec[1].startswith("C>S ") and " b'AUTH guest " in rec[1], "the recording starts with the greeting and an AUTH line", rec[:2])
os.unlink("/tmp/ch35-rec.log")

# ---- exercise answers: the digest identification (exercise 3) and the documentation exercise
claim("R3", qtp.digest("c0de0000", SECRET) == "%08x" % zlib.crc32(b"c0de0000:" + SECRET.encode()), "digest function = zlib.crc32 of nonce:secret")
poly = subprocess.run("objdump -d --no-show-raw-insn -M intel out/qtpc | grep -c 'edb88320'", shell=True, cwd=CH, capture_output=True, text=True).stdout.strip()
claim("R20", poly != "0", "the client's disassembly contains the immediate 0xedb88320 (CRC-32 polynomial): the way to recognise the digest", poly)
rfc = os.path.join(HERE, "..", "..", "..", "..", "reference", "manuals", "rfc")
claim("R21", any("1952" in f for f in os.listdir(rfc)) and "EDB88320" in open(os.path.join(rfc, [f for f in os.listdir(rfc) if "1952" in f][0]), errors="ignore").read().upper(), "RFC 1952 (cached in reference/manuals) defines CRC-32 with the polynomial EDB88320")

# ---- capture.sh and the starter probe (exercises 1 and 4)
cap = subprocess.run(["./capture.sh"], cwd=CH, capture_output=True, text=True, timeout=60).stdout
claim("R19", "wire:\nS>C 15 b'QTP/1 c0de0000\\n'\nC>S 20 b'AUTH guest edc04de1\\n'\n" in cap and "C>S 26 b'PUT jobs 14\\nbuild the docs'" in cap, "capture.sh records the session: AUTH guest edc04de1 after nonce c0de0000; the PUT header and its payload arrive as one burst of 26 bytes", cap[:300])
srv = start([os.path.join(CH, "out", "qtpd"), str(P_C), SECRETFILE])
pr = subprocess.run([sys.executable, "-I", os.path.join(HERE, "probe_solution.py"), str(P_C), "guest", "PUT jobs 5\\nhello", "GET jobs\\n"], capture_output=True, text=True, timeout=30).stdout
stop(srv)
claim("R3", "greeting: b'QTP/1 c0de0000'" in pr and "received: b'OK welcome guest\\nOK 1000\\nMSG 1000 5\\nhello\\n'" in pr, "probe_solution.py (probe.py with digest() written) talks to the server", pr)
starter = subprocess.run([sys.executable, "-I", os.path.join(CH, "probe.py")], capture_output=True, text=True, timeout=30)
claim("R3", "probe.py PORT USER STEP" in (starter.stdout + starter.stderr), "the starter probe.py prints its usage when called without arguments", starter.stderr[:200])

# ---- spec.md and this checker agree
text = open(os.path.join(HERE, "spec.md")).read()
cited = set(re.findall(r"\bR\d+\b", text))
want = {f"R{i}" for i in range(1, 17)}
claim("R0", cited == want and want <= seen, "spec.md numbers R1-R16 and the checker tests each of them", (sorted(cited - want), sorted(want - seen)))
print("all checks pass" if not failed else f"{failed} FAILED")
sys.exit(1 if failed else 0)
