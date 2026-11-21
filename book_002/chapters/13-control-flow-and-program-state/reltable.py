#!/usr/bin/env python3
"""reltable.py BINARY TABLE COUNT - read a position-independent jump table (COUNT signed 32-bit offsets, each relative to the table's own
address) and print where each case jumps. Companion of switches.py."""
import struct, subprocess, sys

binary, table, count = sys.argv[1], int(sys.argv[2], 0), int(sys.argv[3])
for line in subprocess.run(["readelf", "-SW", binary], capture_output=True, text=True).stdout.splitlines():
    parts = line.replace("[", " ").replace("]", " ").split()
    if len(parts) >= 6 and parts[1] == ".rodata":
        sec_addr, sec_off = int(parts[3], 16), int(parts[4], 16)
        break
else:
    sys.exit("no .rodata section")
data = open(binary, "rb").read()
off = table - sec_addr + sec_off
for i in range(count):
    (rel,) = struct.unpack_from("<i", data, off + 4 * i)
    print(f"case {i:2d}: {table + rel:#x}")
