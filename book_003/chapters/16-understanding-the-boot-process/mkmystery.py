#!/usr/bin/env python3
"""mkmystery.py GPT.img BOOT.bin OUT.img - the challenge image: a GPT disk whose sector 0 (the "protective MBR") also carries
boot code. The first 440 bytes of the sector (the code area) are taken from BOOT.bin; the disk id, the partition entries and the
55 AA signature of the original sector 0 are kept."""
import sys

gpt, boot, out = sys.argv[1:4]
disk = bytearray(open(gpt, "rb").read())
code = open(boot, "rb").read()[:440]
disk[:440] = code.ljust(440, b"\0")
open(out, "wb").write(disk)
