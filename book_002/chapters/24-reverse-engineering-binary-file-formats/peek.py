#!/usr/bin/env python3
"""peek.py FILE OFFSET WIDTH - read WIDTH (1, 2, 4 or 8) bytes at OFFSET and show them as an integer both ways: little endian and big endian.
The first thing to do with a field you cannot name: say which of the two readings is a believable number."""
import struct
import sys

path, off, width = sys.argv[1], int(sys.argv[2], 0), int(sys.argv[3])
b = open(path, "rb").read()[off:off + width]
code = {1: "B", 2: "H", 4: "I", 8: "Q"}[width]
print(f"offset {off}: bytes {b.hex(' ')}  little endian {struct.unpack('<' + code, b)[0]}  big endian {struct.unpack('>' + code, b)[0]}")
