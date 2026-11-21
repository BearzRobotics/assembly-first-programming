#!/usr/bin/env python3
"""model_recfilter.py - what the investigation of Chapter 10 recovered about recfilter, written as a program.

Reads records from standard input like recfilter does and prints what recfilter prints. If this model and the real program
agree on thousands of random inputs (check_chapter.py runs them), the recovered logic is right: that is the standard of
proof for a reverse-engineered function."""
import sys

M32 = 0xFFFFFFFF


def checksum(name: bytes, qty: int, code: int) -> int:
    h = 7
    for c in name:
        h = (h * 31 + c) & M32
    h ^= qty
    return (h * 33 + code) & M32


def handle(line: bytes):
    words, p, n = [], 0, len(line)
    while len(words) < 3:
        while p < n and line[p] == 0x20:
            p += 1
        if p >= n or line[p] == 0x0A:
            break
        q = p
        while q < n and line[q] not in (0x20, 0x0A):
            q += 1
        words.append(line[p:q])
        p = q + 1
    if len(words) < 3:
        return "REJECT too few fields"
    name = bytes(c - 32 if 0x61 <= c <= 0x7A else c for c in words[0][:15])
    q = words[1]
    if not q or any(not 0x30 <= c <= 0x39 for c in q) or not 1 <= int(q) <= 99:
        return "REJECT bad quantity"
    c = words[2]
    if not c or any(not (0x30 <= x <= 0x39 or 0x61 <= x <= 0x66) for x in c) or int(c, 16) & M32 == 0:
        return "REJECT bad code"
    qty, code = int(q), int(c, 16) & M32
    return f"OK {name.decode()} {qty * 3 + 1} {checksum(name, qty, code):08x}"


if __name__ == "__main__":
    bad = 0
    for line in sys.stdin.buffer:
        out = handle(line)
        print(out)
        bad += out.startswith("REJECT")
    sys.exit(bad & 0xFF)
