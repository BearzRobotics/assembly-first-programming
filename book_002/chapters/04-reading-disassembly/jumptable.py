#!/usr/bin/env python3
"""jumptable.py BINARY ADDRESS COUNT - print the first COUNT entries of a jump table of 8-byte absolute addresses at ADDRESS.

A compiler that turns a dense switch into a table leaves an instruction like  jmp [rdi*8+0x402088]  : the number is the table's address.
The table itself is data in .rodata: this script reads it, and prints which case jumps where.
"""
import struct
import subprocess
import sys

binary, addr, count = sys.argv[1], int(sys.argv[2], 0), int(sys.argv[3])
# find the file offset of the address through the section headers
for line in subprocess.run(["readelf", "-SW", binary], capture_output=True, text=True).stdout.splitlines():
    parts = line.replace("[", " ").replace("]", " ").split()
    if len(parts) >= 6 and parts[1] == ".rodata":
        sec_addr, sec_off, sec_size = int(parts[3], 16), int(parts[4], 16), int(parts[5], 16)
        break
else:
    sys.exit("no .rodata section")
data = open(binary, "rb").read()
off = addr - sec_addr + sec_off
for i in range(count):
    (target,) = struct.unpack_from("<Q", data, off + 8 * i)
    print(f"case {i}: jumps to {target:#x}")
