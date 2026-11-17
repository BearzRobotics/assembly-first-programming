#!/usr/bin/env python3
"""Exercise 3, the thirteenth file: a copy of hello_raw whose first PT_LOAD has p_memsz smaller than p_filesz."""
import struct
import sys

out = sys.argv[1] if len(sys.argv) > 1 else "out/bad/mem-smaller"
b = bytearray(open("zig-out/bin/hello_raw", "rb").read())
ph1 = 64 + 56                          # the first PT_LOAD (the entry before it is PT_PHDR)
struct.pack_into("<Q", b, ph1 + 40, 0x100)   # p_memsz = 0x100 < p_filesz = 0x1fc
open(out, "wb").write(b)
