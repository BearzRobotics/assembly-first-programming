#!/usr/bin/env python3
"""Exercise 1: decode the boot sector of fat16.img by hand (struct only), decide FAT12/16/32 from the cluster count, and print the
numbers `imgtool identify` and `fsck.fat -v` must agree with. Usage: ex1_bpb.py"""
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import IMAGES

d = open(os.path.join(IMAGES, "fat16.img"), "rb").read(512)
bps, spc, reserved, nfats, root_entries, total16 = struct.unpack_from("<HBHBHH", d, 11)
fatsz = struct.unpack_from("<H", d, 22)[0]
if total16 == 0:                                   # 65536 sectors do not fit in 16 bits: the 32-bit field at offset 32 holds the count
    total16 = struct.unpack_from("<I", d, 32)[0]
    print("total sectors: the 16-bit field is 0, so the 32-bit field at offset 32 is used")
root_sectors = (root_entries * 32 + bps - 1) // bps
data_start = reserved + nfats * fatsz + root_sectors
clusters = (total16 - data_start) // spc
kind = 12 if clusters < 4085 else 16 if clusters < 65525 else 32
print(f"bytes per sector {bps}, sectors per cluster {spc}, reserved {reserved}, fats {nfats}, root entries {root_entries}")
print(f"total sectors {total16}, sectors per fat {fatsz}, root directory {root_sectors} sectors, data starts at sector {data_start}")
print(f"data clusters {clusters}: FAT{kind} (the type is decided by the count: below 4085 is FAT12, below 65525 is FAT16)")
print(f"the boot sector's own type string says {d[54:62].decode().strip()!r}: informational, never used to decide")
