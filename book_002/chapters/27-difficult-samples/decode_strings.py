#!/usr/bin/env python3
"""decode_strings.py BINARY - decode flat's two masked strings: the table symbols usage_enc and fmt_enc (nm finds them in the unstripped build),
every byte XORed with a key that starts at 0x37 and grows by 0x11 after each byte (found in the disassembly of unmask)."""
import re, subprocess, sys
path = sys.argv[1]
elf = open(path, "rb").read()
sects = subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout
va, off = (int(x, 16) for x in re.search(r"\]\s+\.rodata\s+PROGBITS\s+([0-9a-f]+)\s+([0-9a-f]+)", sects).groups())
for line in subprocess.run(["nm", "-S", path], capture_output=True, text=True).stdout.splitlines():
    p = line.split()
    if len(p) == 4 and p[3] in ("usage_enc", "fmt_enc"):
        addr, size = int(p[0], 16), int(p[1], 16)
        data, key, out = elf[off + addr - va: off + addr - va + size], 0x37, []
        for b in data:
            out.append(b ^ key); key = (key + 0x11) & 0xFF
        print(f"{p[3]:<10} {size:2} bytes at {addr:#x}: {bytes(out)!r}")
