#!/usr/bin/env python3
"""entropy.py FILE [BLOCK] - Shannon entropy (bits per byte, 0..8) of each BLOCK-byte block of FILE (default 256), as a table and a bar.
Plain text and code are low (1..6); compressed and encrypted data are near 8 and cannot be told apart by this number alone."""
import math, sys
data = open(sys.argv[1], "rb").read() if len(sys.argv) > 1 else b""
n = int(sys.argv[2]) if len(sys.argv) > 2 else 256
def entropy(b):
    return abs(-sum(c / len(b) * math.log2(c / len(b)) for c in [b.count(x) for x in set(b)]))
if __name__ != "__main__":
    sys.exit()
for off in range(0, len(data), n):
    b = data[off:off + n]
    h = entropy(b)
    print(f"{off:06x}  {h:4.2f}  {'#' * round(h * 4)}")
