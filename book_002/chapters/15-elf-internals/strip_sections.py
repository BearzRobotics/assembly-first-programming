#!/usr/bin/env python3
"""strip_sections.py IN OUT - copy an ELF64 file, zeroing e_shoff, e_shentsize, e_shnum and e_shstrndx.
The loader never reads section headers, so the program still runs; tools that need sections do not."""
import struct
import sys

data = bytearray(open(sys.argv[1], "rb").read())
assert data[:4] == b"\x7fELF" and data[4] == 2, "ELF64 only"
struct.pack_into("<Q", data, 0x28, 0)           # e_shoff
struct.pack_into("<HHH", data, 0x3A, 0, 0, 0)   # e_shentsize, e_shnum, e_shstrndx
open(sys.argv[2], "wb").write(data)
import os
os.chmod(sys.argv[2], 0o755)
