#!/usr/bin/env python3
"""Split a 48-bit x86-64 virtual address into the four page-table indices and the page offset (4 KiB pages)."""
import sys
va = int(sys.argv[1], 0)
assert va < 1 << 48 or va >= 0xFFFF800000000000, "not canonical"
print("address %#018x" % va)
for name, shift in (("PML4", 39), ("PDPT", 30), ("PD", 21), ("PT", 12)):
    print("  %-4s index %3d (bits %d..%d)" % (name, (va >> shift) & 0x1FF, shift + 8, shift))
print("  page offset %#x (bits 11..0)" % (va & 0xFFF))
print("  canonical:", "yes" if (va >> 47) in (0, 0x1FFFF) else "no")
