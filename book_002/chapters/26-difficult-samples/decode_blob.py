#!/usr/bin/env python3
"""decode_blob.py BINARY - decode selfmod's 20-byte array (the data symbol `blob`; found from the decode loop in a stripped build) with the key 0x5c
that the loop uses, and print it as hex (the bytes of the function that the program will execute)."""
import re, subprocess, sys
path = sys.argv[1]
elf = open(path, "rb").read()
sects = subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout
va, off = (int(x, 16) for x in re.search(r"\]\s+\.rodata\s+PROGBITS\s+([0-9a-f]+)\s+([0-9a-f]+)", sects).groups())
for line in subprocess.run(["nm", "-S", path], capture_output=True, text=True).stdout.splitlines():
    p = line.split()
    if len(p) == 4 and p[3] == "blob":
        addr, size = int(p[0], 16), int(p[1], 16)
        raw = elf[off + addr - va: off + addr - va + size]
        print(f"blob: {size} bytes at {addr:#x}")
        print("masked :", raw.hex(" "))
        print("decoded:", bytes(b ^ 0x5C for b in raw).hex(" "))
