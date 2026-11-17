#!/usr/bin/env python3
"""corrupt.py IN OFFSET HEXBYTE[,HEXBYTE...] OUT - write a copy of IN with the bytes at OFFSET replaced (a way to break an image on purpose)."""
import sys

src, off, hexbytes, dst = sys.argv[1], int(sys.argv[2], 0), sys.argv[3], sys.argv[4]
data = bytearray(open(src, "rb").read())
new = bytes(int(h, 16) for h in hexbytes.split(","))
data[off:off + len(new)] = new
open(dst, "wb").write(data)
