#!/usr/bin/env python3
"""compare_dump.py - compare the memory dump made by unpack.gdb with the .text and .rodata of the program that was packed (out/keycheck)."""
import re, subprocess
sections = subprocess.run(["readelf", "-SW", "out/keycheck"], capture_output=True, text=True).stdout
orig = open("out/keycheck", "rb").read()
for name, dump, base in ((".text", "out/dump_text.bin", 0x401000), (".rodata", "out/dump_rodata.bin", 0x486000)):
    m = re.search(r"\]\s+" + re.escape(name) + r"\s+PROGBITS\s+([0-9a-f]+)\s+([0-9a-f]+)\s+([0-9a-f]+)", sections)
    va, off, size = (int(x, 16) for x in m.groups())
    mem = open(dump, "rb").read()[va - base: va - base + size]
    print(f"{name:<8} {size:7} bytes at {va:#x}: {'identical' if mem == orig[off:off + size] else 'DIFFERENT'}")
