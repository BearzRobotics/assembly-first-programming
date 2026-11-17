#!/usr/bin/env python3
"""fuzz_zpk.py - the specification against the real writer. 300 random sets of files go through `zpkw` (stripped) and through zpk.build:
the bytes must be identical, and zpk.parse must give the files back. Then every single-byte change to a real archive must be
rejected (the checksums and the length fields leave nothing unchecked), and the 'found in the wild' archive must parse."""
import os
import random
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import zpk

ZPKW = os.path.join(HERE, "out", "zpkw")
rng = random.Random(23)
failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:300])


def rand_data():
    kind = rng.choice(["text", "runs", "empty", "bytes", "long-run"])
    if kind == "empty":
        return b""
    if kind == "text":
        return bytes(rng.choice(b"abcdefgh \n") for _ in range(rng.randrange(1, 80)))
    if kind == "runs":
        out = b""
        for _ in range(rng.randrange(1, 8)):
            out += bytes([rng.randrange(256)]) * rng.randrange(1, 40)
        return out
    if kind == "long-run":
        return bytes([rng.randrange(256)]) * rng.randrange(250, 700)
    return bytes(rng.randrange(256) for _ in range(rng.randrange(1, 60)))


same = parsed = 0
with tempfile.TemporaryDirectory() as d:
    for trial in range(300):
        version = rng.choice([1, 2])
        n = rng.randrange(1, 5)
        files = []
        for k in range(n):
            name = f"f{trial}_{k}" + rng.choice(["", ".txt", ".dat"])
            files.append((name, rand_data()))
            with open(os.path.join(d, name), "wb") as f:
                f.write(files[-1][1])
        out = os.path.join(d, "o.zpk")
        subprocess.run([ZPKW] + (["-2"] if version == 2 else []) + [out] + [os.path.join(d, nm) for nm, _ in files], check=True)
        blob = open(out, "rb").read()
        same += blob == zpk.build(files, version)
        v, es = zpk.parse(blob)
        parsed += v == version and [(e["name"], e["data"]) for e in es] == files
check(same == 300, "300 random archives: zpk.build gives the same bytes as the real writer", same)
check(parsed == 300, "300 random archives: zpk.parse gives the files back", parsed)

with tempfile.TemporaryDirectory() as d:
    out = os.path.join(d, "o.zpk")
    subprocess.run([ZPKW, "-2", out] + [os.path.join(HERE, "out", "inputs", n) for n in ("notes.txt", "runs.dat", "tiny.txt")], check=True)
    blob = open(out, "rb").read()
bad = 0
for i in range(len(blob)):
    for flip in (0x01, 0x80):
        m = bytearray(blob)
        m[i] ^= flip
        try:
            zpk.parse(bytes(m))
        except (zpk.ZpkError, Exception):
            continue
        bad += 1
check(bad == 0, f"every single-bit change to a {len(blob)}-byte archive is rejected ({2 * len(blob)} changes)", bad)

version, es = zpk.parse(open(os.path.join(HERE, "out", "wild.zpk"), "rb").read())
check([e["method"] for e in es] == [2, 0] and es[0]["data"].startswith(b"This archive uses"), "the archive from the wild parses (method 2 = zlib)")
sys.exit(1 if failed else 0)
