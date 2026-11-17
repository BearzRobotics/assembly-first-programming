#!/usr/bin/env python3
"""Exercise 4: find the deleted file in /docs of fat16.img and get its content back. A deleted entry keeps everything but its first
byte (0xE5). Real deletion also frees the file's clusters in the FAT (so does the fixture builder): the data is still in the data area, but nothing
links to it, so recovery has to assume that the file's clusters were consecutive. The entry's first cluster and size are enough for a file that was.
Usage: ex4_deleted.py"""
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
docs = next(e for k in range(0, root_entries * 32, 32) for e in [d[root + k:root + k + 32]] if e[:11] == b"DOCS~1     ")
cluster = struct.unpack_from("<H", docs, 26)[0]
raw = d[data + (cluster - 2) * spc * 512:data + (cluster - 1) * spc * 512]
for i in range(0, len(raw), 32):
    e = raw[i:i + 32]
    if e[0] == 0xE5 and e[11] != 0x0F:
        first, size = struct.unpack_from("<H", e, 26)[0], struct.unpack_from("<I", e, 28)[0]
        name = "?" + e[1:8].decode().rstrip() + "." + e[8:11].decode().rstrip()
        body = d[data + (first - 2) * spc * 512:][:size]
        print(f"deleted entry: first byte 0xE5, the rest of the alias is {name[1:]!r}, {size} bytes, first cluster {first}")
        print("content:", body.decode().rstrip())
