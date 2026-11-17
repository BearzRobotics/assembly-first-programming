#!/usr/bin/env python3
"""check_ch24.py - re-derive the Chapter 24 exercise answers (run `make` in the chapter directory first)."""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "24-reverse-engineering-network-protocols")
os.chdir(CH)
sys.path.insert(0, CH)
sys.path.insert(0, HERE)
import kvp
import kvp2_scan
import probe
failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:500])


def sh(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=CH, timeout=120).stdout


subprocess.run(["make", "-s"], cwd=CH, check=True, capture_output=True)

# ex1 / ex2
hexl = sh("./demos.sh capture_hex").splitlines()
check(hexl[0] == "> 01 01 00 07 4b 56 50 01 6b 76 63 3f" and kvp.checksum(bytes.fromhex(hexl[0][2:])[:-1]) == 0x3f
      and sum(bytes.fromhex("01010007 4b565001 6b7663")) == 0x23f, "ex1: the HELLO frame, and its checksum 0x23f -> 0x3f")
check(kvp.encode(3, 9, b"ab").hex(" ") == "03 09 00 02 61 62 d1", "ex2: GET 'ab' seq 9 = 03 09 00 02 61 62 d1")

# ex3
r = probe.run("./out/kvd", "seq-echo")
check("seq 200: NOTFOUND" in r[1], "ex3: the server echoes seq 200", r)
two = probe.show(probe.batch("./out/kvd", [probe.HELLO, kvp.encode(3, 5, b"a"), kvp.encode(3, 5, b"a")]))
check(two[0].count("seq 5: NOTFOUND") == 2, "ex3: the same seq twice is answered twice (not checked)", two)

# ex3: the C client's counter wraps modulo 256
subprocess.run(["./kvsession.sh", "./out/kvd", "./out/kvc", "out/demo/wrap.log"] + ["get a"] * 300, cwd=CH, capture_output=True, timeout=120)
import ast
seqs = []
for line in open("out/demo/wrap.log"):
    tag, _n, rest = line.split(" ", 2)
    if tag == "C>S":
        seqs += [s for _t, s, _p in kvp.frames(ast.literal_eval(rest.strip()))]
check(seqs[:3] == [1, 2, 3] and 255 in seqs and 0 in seqs and seqs[255] == 0, "ex3: kvc's sequence numbers wrap modulo 256 (the 256th request has seq 0)", seqs[250:260])

# ex4
p = probe.run("./out/kvd", "pipelined")
check(p == ["seq 1: WELCOME: session 0x00001000, max value 64; seq 2: OK; seq 3: VALUE: 'v'"], "ex4: three requests in one send, three answers", p)
tr = sh("./demos.sh tcp_strace")
check('read(3, "\\201\\1\\0\\6", 4)' in tr and "read(3, " in tr and ", 7)" in tr, "ex4: the client reads a 4-byte header, then the rest (7 bytes for WELCOME)", tr)

# ex5
k = probe.run("./out/kvd", "keys-64")
sf = probe.run("./out/kvd", "store-full")
check("seq 3: ERROR: code 3, 'value too long'" in k and "seq 10: ERROR: code 7, 'store full'" in sf and sf[-1] == "seq 20: OK",
      "ex5: 64 bytes fit, 65 do not; the ninth key does not, an update does", (k, sf))
check(kvp.describe(0x81, bytes.fromhex("000010000040")).endswith("max value 64"), "ex5: WELCOME announces the 64-byte limit")

# ex6
u = sh("./demos.sh udp_strace")
check('sendto(3, "KVP?", 4, 0' in u and 'recvfrom(3, "KVP1 tcp=18401\\n"' in u and "connect(" not in u, "ex6: UDP: sendto and recvfrom, no connect, text answer", u)
check(probe.run("./out/kvd", "udp-junk") == ["udp reply: (none within 1 s)"], "ex6: a datagram that is not 'KVP?' gets no answer")

# challenge
v1 = kvp2_scan.accepted(kvp2_scan.scan("./out/kvd2", 1))
v2 = kvp2_scan.accepted(kvp2_scan.scan("./out/kvd2", 2))
check(sorted(v1) == [2, 3, 4, 5] and sorted(v2) == [2, 3, 4, 5, 6, 7], "challenge: the scan finds 0x06 and 0x07, and only in a version 2 session", (sorted(v1), sorted(v2)))
check(v2[6][0] == 0x85 and len(v2[6][1]) == 2, "challenge: 0x06 is answered by response type 0x85 with 2 bytes", v2[6])
h2 = kvp.encode(1, 1, b"KVP\x02probe")
reqs = [h2, kvp.encode(6, 2), kvp.encode(2, 3, b"\x04blue" + b"ish"[:0] + b"b"), kvp.encode(2, 4, b"\x01xy"), kvp.encode(6, 5),
        kvp.encode(7, 6, b"\x04blue" + b"ish"), kvp.encode(3, 7, b"blue"), kvp.encode(7, 8, b"\x04nope" + b"z"),
        kvp.encode(7, 9, b"\x04blue" + b"z" * 70), kvp.encode(4, 10, b"x"), kvp.encode(6, 11), kvp.encode(6, 12, b"ignored")]
(_, data, _), = probe.batch("./out/kvd2", reqs)
got = {s: (t, pl) for t, s, pl in kvp.frames(data)}
check(got[2] == (0x85, b"\x00\x00") and got[5] == (0x85, b"\x00\x02") and got[11] == (0x85, b"\x00\x01") and got[12] == (0x85, b"\x00\x01"),
      "challenge: COUNT answers 0, 2, 1 keys (and ignores a payload)", got)
check(got[6] == (0x80, b"") and got[7] == (0x82, b"b" + b"ish"[:0] + b"ish"), "challenge: APPEND adds to the end of the value ('b' + 'ish' = 'bish')", got)
check(got[8] == (0x83, b"") and got[9][0] == 0x8F and got[9][1][0] == 3, "challenge: APPEND on a missing key is NOTFOUND; too long is ERROR 3", got)
disc = sh("./out/kvd2 18401 > out/demo/d2.out & sp=$!; for i in $(seq 1 100); do grep -q ready out/demo/d2.out && break; sleep 0.05; done; ./out/kvc udp 18401; kill $sp; wait $sp 2>/dev/null")
check(disc == "KVP2 tcp=18401\n", "challenge: kvd2's discovery answer says KVP2", disc)
v1h = probe.show(probe.batch("./out/kvd2", [probe.HELLO, kvp.encode(6, 2)]))
check("unknown request" in v1h[0], "challenge: in a version 1 session 0x06 is an unknown request", v1h)
sys.exit(1 if failed else 0)
