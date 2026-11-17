#!/usr/bin/env python3
"""crcfind.py FILE OFFSET - what does the 4-byte field at OFFSET check?  Try the common 32-bit checksums (CRC-32, Adler-32), over every
slice FILE[a:b] that does not include the field itself, with the field read both ways; print the slices that match.
(The method of Chapter 23.6: when you suspect a checksum, you do not have to guess the range, you can search for it.)"""
import struct
import sys
import zlib

path, off = sys.argv[1], int(sys.argv[2], 0)
blob = open(path, "rb").read()
field = blob[off:off + 4]
want = {"little endian": struct.unpack("<I", field)[0], "big endian": struct.unpack(">I", field)[0]}
algos = {"CRC-32": zlib.crc32, "Adler-32": zlib.adler32}
hits = 0
for a in range(len(blob)):
    for b in range(a + 1, len(blob) + 1):
        if a < off + 4 and b > off:
            continue
        for an, fn in algos.items():
            v = fn(blob[a:b]) & 0xFFFFFFFF
            for order, w in want.items():
                if v == w:
                    print(f"{an} of bytes {a}..{b - 1} ({b - a} bytes) = the field read {order}")
                    hits += 1
if not hits:
    print("no slice matches")
