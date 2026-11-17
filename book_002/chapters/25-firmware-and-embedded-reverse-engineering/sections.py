#!/usr/bin/env python3
"""sections.py IMAGE [DIR] - parse the ACME image header and table (section 25.4) and print them; with DIR, write each section to DIR/NAME.bin."""
import math, os, struct, sys


def entropy(b):
    return abs(-sum(c / len(b) * math.log2(c / len(b)) for c in [b.count(x) for x in set(b)]))


img = open(sys.argv[1], "rb").read()
magic, major, minor, total, toff, count, _pad, csum = struct.unpack_from("<8sHHIIIII", img, 0)
print(f"magic {magic!r} version {major}.{minor} total {total} table@{toff} entries {count} checksum {'ok' if sum(img[:28]) == csum else 'BAD'}")
for i in range(count):
    name, off, ln = struct.unpack_from("<8sII", img, toff + 16 * i)
    name = name.rstrip(b"\0").decode()
    print(f"  {name:<7} offset {off:#07x} length {ln:5}  entropy {entropy(img[off:off + ln]):.2f} bits/byte")
    if len(sys.argv) > 2:
        os.makedirs(sys.argv[2], exist_ok=True)
        open(os.path.join(sys.argv[2], name + ".bin"), "wb").write(img[off:off + ln])
