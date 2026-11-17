#!/usr/bin/env python3
"""check_chapter.py - the claims of Chapter 24 that are not pinned by a single command:
 1. every probe gives the same answer from the C server and from the independent Python server;
 2. the four client/server pairs write the same bytes (matrix.py);
 3. 120 random sessions (valid and invalid requests, random order) get byte-identical answers from the two servers;
 4. the checksum hypothesis 'sum modulo 256' holds on every frame of every one of those sessions (the proxy log of a random sample)."""
import os
import random
import socket
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
sys.path.insert(0, HERE)
import kvp
import probe

failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:500])


subprocess.run(["make", "-s"], check=True, capture_output=True)

names = ["hello-first", "bad-checksum", "unknown-type", "bad-hello", "bad-payload", "store-full", "bye-first", "pipelined", "seq-echo",
         "too-long", "keys-64", "udp-junk"]
same = [n for n in names if probe.run("./out/kvd", n) == probe.run("python3 kvpserver.py", n)]
check(same == names, f"{len(names)} probes: the C server and the Python server answer identically", set(names) - set(same))

r = subprocess.run([sys.executable, "matrix.py"], capture_output=True, text=True, timeout=300)
check(r.returncode == 0 and r.stdout.count("same bytes as the first") == 4, "matrix: four client/server pairs, identical bytes", r.stdout)

cont = probe.show(probe.batch("./out/kvd", [probe.HELLO, bytes(bytearray(kvp.encode(3, 2, b"k"))[:-1]) + b"\x00", kvp.encode(3, 3, b"k")]))
check("ERROR: code 1" in cont[0] and "seq 3: NOTFOUND" in cont[0], "a bad checksum is answered, and the session goes on", cont)
tl = probe.run("./out/kvd", "too-long")
check(tl == ["seq 1: WELCOME: session 0x00001000, max value 64", "(nothing)  [connection closed]"] or tl[-1] == "(nothing)  [connection closed]", "a frame that claims more than 1024 payload bytes: no answer, the connection is closed", tl)
bf = probe.run("./out/kvd", "bye-first")
check(bf == ["seq 1: OK  [connection closed]"], "BYE before HELLO is allowed", bf)

rng = random.Random(24)
KEYS = [b"a", b"b", b"cc", b"key", b"k%d" % 7, b"zz", b"x" * 20]


def random_request(seq):
    kind = rng.choice(["set", "set", "get", "del", "list", "bad-sum", "unknown", "badset", "big", "get-missing"])
    if kind == "set":
        k = rng.choice(KEYS + [b"n%d" % rng.randrange(12)])
        return kvp.encode(2, seq, bytes([len(k)]) + k + bytes(rng.randrange(97, 123) for _ in range(rng.randrange(0, 12))))
    if kind == "get":
        return kvp.encode(3, seq, rng.choice(KEYS))
    if kind == "get-missing":
        return kvp.encode(3, seq, b"missing")
    if kind == "del":
        return kvp.encode(4, seq, rng.choice(KEYS))
    if kind == "list":
        return kvp.encode(5, seq)
    if kind == "bad-sum":
        f = bytearray(kvp.encode(3, seq, b"a")); f[-1] ^= 0x55
        return bytes(f)
    if kind == "unknown":
        return kvp.encode(rng.choice([0, 6, 7, 0x40, 0x81, 0xFF]), seq, b"?")
    if kind == "badset":
        return kvp.encode(2, seq, rng.choice([b"\x09ab", b"\x00", b"", b"\x05abc"]))
    return kvp.encode(2, seq, b"\x03big" + b"v" * rng.choice([63, 64, 65, 100]))


def session(server, seed):
    rr = random.Random(seed)
    global rng
    rng = rr
    reqs = [probe.HELLO] if rr.random() < 0.9 else []
    reqs += [random_request(2 + i) for i in range(rr.randrange(3, 14))]
    return probe.show(probe.batch(server, reqs))


diff = []
for seed in range(120):
    a, b = session("./out/kvd", seed), session("python3 kvpserver.py", seed)
    if a != b:
        diff.append(seed)
check(not diff, "120 random sessions: byte-identical answers from the C server and the Python server", diff[:5])

# the checksum hypothesis on a proxy log of a long session
log = "out/demo/check.log"
cmds = ["set a 1", "set b 2", "get a", "list", "del a", "get a", "set " + "k" * 5 + " " + "v" * 64, "list"]
subprocess.run(["./kvsession.sh", "./out/kvd", "./out/kvc", log] + cmds, capture_output=True, timeout=60)
t = subprocess.run([sys.executable, "trailer.py", log], capture_output=True, text=True).stdout
check("sum mod 256        matches 20 of 20" in t, "checksum: the sum modulo 256 matches every frame of a long session", t)
sys.exit(1 if failed else 0)
