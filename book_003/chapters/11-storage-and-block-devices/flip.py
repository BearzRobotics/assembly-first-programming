#!/usr/bin/env python3
"""flip.py FILE OFFSET: flip the lowest bit of the byte at OFFSET (decimal or 0x hex). The smallest possible damage."""
import sys
path, off = sys.argv[1], int(sys.argv[2], 0)
with open(path, "r+b") as f:
    f.seek(off); b = f.read(1); f.seek(off); f.write(bytes([b[0] ^ 1]))
print(f"flipped bit 0 of byte {off} ({b[0]:#04x} -> {b[0] ^ 1:#04x})")
