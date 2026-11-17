#!/usr/bin/env python3
"""names.py BINARY TABLE COUNT - read COUNT 8-byte pointers at address TABLE (in a PIE the file holds the relocation addends, i.e. the
unrelocated addresses) and print the C string each points to: how a table of names (an enum's labels) looks from the outside."""
import struct, subprocess, sys

binary, table, count = sys.argv[1], int(sys.argv[2], 0), int(sys.argv[3])
secs = []
for line in subprocess.run(["readelf", "-SW", binary], capture_output=True, text=True).stdout.splitlines():
    parts = line.replace("[", " ").replace("]", " ").split()
    if len(parts) >= 6 and parts[1].startswith("."):
        try:
            secs.append((int(parts[3], 16), int(parts[4], 16), int(parts[5], 16)))
        except ValueError:
            pass
data = open(binary, "rb").read()


def off(addr):
    for a, o, s in secs:
        if a <= addr < a + s:
            return addr - a + o
    raise SystemExit(f"address {addr:#x} is in no section")


for i in range(count):
    (p,) = struct.unpack_from("<Q", data, off(table) + 8 * i)
    o = off(p)
    print(f"{i:2d}  {data[o:data.index(b'\0', o)].decode()}")
