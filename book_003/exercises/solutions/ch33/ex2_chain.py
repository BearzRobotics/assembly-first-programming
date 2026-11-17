#!/usr/bin/env python3
"""Exercise 2: follow the cluster chain of /big.bin on fat32.img through the FAT, by hand (struct only). How many clusters, how many
fragments? Then reassemble the file from the chain. Usage: ex2_chain.py"""
import hashlib
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import IMAGES, fixtures

d = open(os.path.join(IMAGES, "fat32.img"), "rb").read()
spc, reserved, nfats = d[13], struct.unpack_from("<H", d, 14)[0], d[16]
fatsz, root = struct.unpack_from("<I", d, 36)[0], struct.unpack_from("<I", d, 44)[0]
fat = d[reserved * 512:(reserved + fatsz) * 512]
data = (reserved + nfats * fatsz) * 512
cs = spc * 512


def entry(c):
    return struct.unpack_from("<I", fat, 4 * c)[0] & 0x0FFFFFFF


# the root directory is a chain too; find the short entry BIG~1.BIN (big.bin has lower case, so its short name is an alias)
rchain, c = [], root
while c < 0x0FFFFFF8:
    rchain.append(c)
    c = entry(c)
rootdata = b"".join(d[data + (c - 2) * cs:data + (c - 1) * cs] for c in rchain)
print(f"the root directory is {len(rchain)} clusters long")
for i in range(0, len(rootdata), 32):
    e = rootdata[i:i + 32]
    if e[:11] == b"BIG~1   BIN":
        first = (struct.unpack_from("<H", e, 20)[0] << 16) | struct.unpack_from("<H", e, 26)[0]
        size = struct.unpack_from("<I", e, 28)[0]
chain, c = [], first
while c < 0x0FFFFFF8:
    chain.append(c)
    c = entry(c)
fragments = sum(1 for i, c in enumerate(chain) if i == 0 or c != chain[i - 1] + 1)
body = b"".join(d[data + (c - 2) * cs:data + (c - 1) * cs] for c in chain)[:size]
print(f"size {size} bytes, {len(chain)} clusters of {cs} bytes, first cluster {first}, {fragments} fragments")
print("the first five clusters:", chain[:5])
print("reassembled file equals the original:", hashlib.md5(body).digest() == hashlib.md5(fixtures.FAT32_TREE["/big.bin"]).digest())
