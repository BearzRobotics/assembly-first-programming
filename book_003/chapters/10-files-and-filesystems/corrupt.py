#!/usr/bin/env python3
"""corrupt.py IMAGE KIND: damage a TFS1 image in one precise way, so that fsck has something to find.
Kinds: inode-bitmap, block-bitmap, link-count, free-count, metadata-block, shared-block, super-crc."""
import struct, sys, zlib

BS = 1024
path, kind = sys.argv[1], sys.argv[2]
d = bytearray(open(path, "rb").read())
ibm, bbm, itab, dstart = struct.unpack_from("<IIII", d, 16)

def inode_off(n): return itab * BS + (n - 1) * 64

def lookup_first_file():
    # the first inode (after the root) whose mode says "regular file"
    for n in range(2, 64):
        if struct.unpack_from("<H", d, inode_off(n))[0] & 0o170000 == 0o100000:
            return n
    raise SystemExit("no file in the image")

if kind == "inode-bitmap":          # forget that inode 2 is in use
    d[ibm * BS] &= ~0b10
elif kind == "block-bitmap":        # mark an unused block as used (a leak)
    b = dstart + 100
    d[bbm * BS + b // 8] |= 1 << (b % 8)
elif kind == "link-count":
    n = lookup_first_file(); struct.pack_into("<H", d, inode_off(n) + 2, 3)
elif kind == "free-count":          # lie in the superblock, and fix its checksum so only the count is wrong
    (fb,) = struct.unpack_from("<I", d, 32); struct.pack_into("<I", d, 32, fb + 7)
    struct.pack_into("<I", d, 60, zlib.crc32(bytes(d[:60])))
elif kind == "metadata-block":      # point a direct block into the inode table
    n = lookup_first_file(); struct.pack_into("<I", d, inode_off(n) + 12, itab)
elif kind == "shared-block":        # two files claim the same block
    n = lookup_first_file()
    (first,) = struct.unpack_from("<I", d, inode_off(n) + 12)
    for m in range(n + 1, 64):
        if struct.unpack_from("<H", d, inode_off(m))[0] & 0o170000 == 0o100000:
            struct.pack_into("<I", d, inode_off(m) + 12, first); break
elif kind == "super-crc":
    d[10] ^= 1
else:
    raise SystemExit("unknown kind " + kind)
open(path, "wb").write(d)
