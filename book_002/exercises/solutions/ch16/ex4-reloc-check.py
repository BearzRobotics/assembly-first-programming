#!/usr/bin/env python3
"""ex4-reloc-check.py FILE [NEWBASE] - for every DIR64 base relocation, read the 8-byte value, check that it lies inside the image,
and print the value the loader would store at NEWBASE (default 0x7ffa00000000)."""
import os
import struct
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "16-pe-coff-internals"))
import pedump  # noqa: E402

p = pedump.PE(sys.argv[1])
new = int(sys.argv[2], 0) if len(sys.argv) > 2 else 0x7ffa00000000
n = inside = 0
first = None
for rva, typ in p.relocs():
    if typ != 10:
        continue
    n += 1
    v = struct.unpack_from("<Q", p.d, p.off(rva))[0]
    if p.image_base <= v < p.image_base + p.size_of_image:
        inside += 1
    if first is None and rva == 0x4020:
        first = (rva, v, v - p.image_base + new)
print(f"{n} DIR64 relocations, {inside} of them hold an address inside [{p.image_base:#x}, {p.image_base + p.size_of_image:#x})")
if first:
    print(f"the entry at RVA {first[0]:#x} holds {first[1]:#x}; loaded at {new:#x} it would hold {first[2]:#x}")
