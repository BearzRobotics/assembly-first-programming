#!/usr/bin/env python3
"""check_ch23.py - re-derive the Chapter 23 exercise answers (run `make` in the chapter directory first)."""
import os
import re
import struct
import subprocess
import sys
import tempfile
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "23-reverse-engineering-binary-file-formats")
os.chdir(CH)
sys.path.insert(0, CH)
sys.path.insert(0, HERE)
import qsb_parse
import zpk
failed = 0


def sh(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=CH, timeout=300)


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:400])


subprocess.run(["make", "-s"], cwd=CH, check=True, capture_output=True)

# ex1
heads = {f: open(f"out/demo/unknown/{f}", "rb").read(6).hex() for f in ("a.bin", "b.bin", "c.bin", "d.bin")}
fb = {f: sh(f"file -b out/demo/unknown/{f}").stdout for f in heads}
check(heads == {"a.bin": "5a504b020100", "b.bin": "d75153420d0a", "c.bin": "1f8b08000000", "d.bin": "7f454c460201"}
      and fb["a.bin"].strip() == "data" and fb["b.bin"].strip() == "data" and "gzip" in fb["c.bin"] and "ELF 64-bit" in fb["d.bin"],
      "ex1: a=ZPK v2, b=data (QSB), c=gzip, d=ELF", (heads, fb))

# ex2
one = open("out/demo/one.zpk", "rb").read()
i = one.index(b"\x08tiny.txt")
nl = one[i]
meth = one[i + 1 + nl]
rl, sl = struct.unpack(">II", one[i + 2 + nl:i + 10 + nl])
crc = struct.unpack("<I", one[i + 10 + nl:i + 14 + nl])[0]
check((nl, meth, rl, sl, crc) == (8, 0, 3, 3, 0xed6f7a7a) and zlib.crc32(b"hi\n") == crc, "ex2: tiny.txt entry: name 8, stored, raw 3, stored 3, CRC 0xed6f7a7a")

# ex3
t = bytearray(open("out/demo/tiny.zpk", "rb").read())
t[-1] ^= 1
try:
    zpk.parse(bytes(t)); r1 = "accepted"
except zpk.ZpkError as e:
    r1 = str(e)
t2 = bytearray(t)
t2[-7:-3] = struct.pack("<I", zlib.crc32(bytes(t2[-3:])))   # the entry's own CRC, recomputed for the changed data
try:
    zpk.parse(bytes(t2)); r2 = "accepted"
except zpk.ZpkError as e:
    r2 = str(e)
check(r1 == "file checksum mismatch" and r2 == "file checksum mismatch", "ex3: a changed stored byte, and a changed byte plus fixed entry CRC, both fail the file checksum", (r1, r2))
t3 = bytearray(t2)
t3[12:16] = struct.pack("<I", zlib.crc32(bytes(t3[16:])))
try:
    v, es = zpk.parse(bytes(t3)); r3 = es[0]["data"]
except zpk.ZpkError as e:
    r3 = str(e)
check(isinstance(r3, bytes) and r3 != b"hi\n", "ex3: with both checksums recomputed the altered archive is valid (a checksum is not a signature)", r3)

# ex4
def packed(n):
    with tempfile.TemporaryDirectory() as d:
        open(f"{d}/x", "wb").write(b"a" * n)
        subprocess.run(["./out/zpkw", f"{d}/x.zpk", f"{d}/x"], check=True)
        b = open(f"{d}/x.zpk", "rb").read()
        return b[18], b[31:]
m256, d256 = packed(256)
m255, d255 = packed(255)
check((m256, d256) == (1, bytes([255, 0x61, 1, 0x61])) and (m255, d255) == (1, bytes([255, 0x61])), "ex4: 256 identical bytes -> ff 61 01 61; 255 -> ff 61")

# ex5
def mt(env):
    with tempfile.TemporaryDirectory() as d:
        subprocess.run(f"{env} ./out/zpkw -2 {d}/t.zpk out/inputs/tiny.txt", shell=True, check=True)
        return open(f"{d}/t.zpk", "rb").read()[26:30]
check(mt("") == bytes.fromhex("00f15365") and mt("ZPK_MTIME=1") == bytes.fromhex("01000000") and "ZPK_MTIME" in sh("strings -n 5 out/zpkw").stdout,
      "ex5: ZPK_MTIME (found by strings) sets the four bytes at offset 26; default 1700000000")

# ex6
check(sh("objdump -d -M intel out/zpkw | grep -c edb88320").stdout.strip() == "1" and sh("strings -n 5 out/zpkw | grep -cx ZPK").stdout.strip() == "0"
      and sh("strings -n 3 out/zpkw | grep -cx ZPK").stdout.strip() == "1", "ex6: one 0xedb88320 immediate; ZPK is invisible to strings -n 5, found with -n 3")

# ex7
v, es = zpk.parse(open("out/wild.zpk", "rb").read())
blob = open("out/wild.zpk", "rb").read()
stored = blob[blob.index(b"\x0areadme.txt") + 1 + 10 + 1 + 4 + 12:][:es[0]["stored_len"]]
text = es[0]["data"]
check(stored[:2].hex() == "78da" and (es[0]["raw_len"], es[0]["stored_len"]) == (318, 63) and zlib.compress(text, 9)[:2].hex() == "78da"
      and zlib.compress(text, 6)[:2].hex() == "789c" and zlib.compress(text, 1)[:2].hex() == "7801", "ex7: wild.zpk entry 1: 318 -> 63 bytes, header 78 da (level 9); levels 6 and 1 give 78 9c, 78 01")

# doc
check(sh("file --mime-type -b out/demo/unknown/a.bin").stdout.strip() == "application/octet-stream"
      and sh("file --mime-type -b out/demo/unknown/c.bin").stdout.strip() == "application/gzip"
      and open("out/demo/unknown/c.bin", "rb").read()[:8].hex() == "1f8b080000000000", "doc: --mime-type; gzip -n header has no name and time 0")

# challenge
for n in (1, 2):
    exp = open(os.path.join(HERE, f"challenge-expected-{n}.txt")).read().rstrip("\n")
    got = "\n".join(qsb_parse.parse(open(f"out/mystery{n}.qsb", "rb").read()))
    check(got == exp, f"challenge: parser output for mystery{n}.qsb equals the expected tree")
m2 = open("out/mystery2.qsb", "rb").read()
bad = 0
for i in range(len(m2)):
    for bit in range(8):
        x = bytearray(m2); x[i] ^= 1 << bit
        try:
            qsb_parse.parse(bytes(x))
            bad += 1
        except Exception:
            pass
check(bad == 0, f"challenge: every single-bit change to mystery2.qsb is rejected ({8 * len(m2)} changes)", bad)
sys.exit(1 if failed else 0)
