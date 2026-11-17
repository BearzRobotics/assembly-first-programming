#!/usr/bin/env python3
"""Exercise 3: take apart the directory entries of "Long File Name.txt" in /docs of fat16.img, by hand. How many long-name entries
precede the short one, what is the short name (the alias), and does the checksum stored in them match? Usage: ex3_lfn.py"""
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import IMAGES

d = open(os.path.join(IMAGES, "fat16.img"), "rb").read()
spc, reserved, nfats, root_entries = d[13], struct.unpack_from("<H", d, 14)[0], d[16], struct.unpack_from("<H", d, 17)[0]
fatsz = struct.unpack_from("<H", d, 22)[0]
root = (reserved + nfats * fatsz) * 512
data = root + root_entries * 32


def short_entries(raw):
    return [raw[i:i + 32] for i in range(0, len(raw), 32)]


# the directory "docs": a short entry "DOCS" in the root points to its cluster
docs = next(e for e in short_entries(d[root:data]) if e[:11] == b"DOCS~1     ")
cluster = struct.unpack_from("<H", docs, 26)[0]
raw = d[data + (cluster - 2) * spc * 512:data + (cluster - 1) * spc * 512]
ents = short_entries(raw)
i = next(k for k, e in enumerate(ents) if e[:11] == b"LONGFI~1TXT")      # the short entry: the long-name entries come just before it
lfn = []
k = i - 1
while ents[k][11] == 0x0F:
    lfn.append(ents[k])                                                   # last piece of the name first
    k -= 1
lfn.reverse()
short = ents[i]
cks = 0
for c in short[:11]:
    cks = (((cks >> 1) | ((cks & 1) << 7)) + c) & 0xFF
print(f"{len(lfn)} long-name entries (orders {[hex(e[0]) for e in lfn]}), then the short entry {short[:11].decode()!r}")
print(f"checksum of the short name {cks}, stored in the long-name entries {sorted({e[13] for e in lfn})}")
chars = b"".join(e[1:11] + e[14:26] + e[28:32] for e in sorted(lfn, key=lambda e: e[0] & 0x3F)).decode("utf-16-le")
print("the name, 13 characters to an entry, ended by NUL and padded with FFFF:", repr(chars.split("\0")[0]))
