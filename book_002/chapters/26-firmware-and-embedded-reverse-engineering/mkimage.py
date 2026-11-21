#!/usr/bin/env python3
"""mkimage.py OUT - build the composite firmware image of the "ACME" node (written for this book; it is the answer key of section 26.4).

Layout (all numbers little-endian):
  header, 32 bytes:   magic "ACMEFW1\\0" (8) | major u16 (offset 8) | minor u16 (10) | total length u32 (12) | table offset u32 (16) |
                      table count u32 (20) | padding u32 (24) | header checksum u32 (28: the sum of bytes 0..27)
  table, 16 bytes per entry: name (8 bytes, NUL padded) | offset u32 | length u32
  sections, each starting at a multiple of 256, gaps filled with 0xFF (the erased state of flash)
"""
import random, struct, subprocess, sys, tempfile, zlib, os

HERE = os.path.dirname(os.path.abspath(__file__))
out = sys.argv[1]

def squash():
    d = tempfile.mkdtemp()
    img = os.path.join(d, "rootfs.sqsh")
    subprocess.run(["mksquashfs", os.path.join(HERE, "rootfs-src", "tree"), img, "-comp", "gzip", "-all-time", "0", "-mkfs-time", "0",
                    "-all-root", "-no-progress", "-quiet", "-noappend", "-processors", "1"], check=True, capture_output=True)
    return open(img, "rb").read()

boot = open(os.path.join(HERE, "out", "rv_boot.bin"), "rb").read()
avr = open(os.path.join(HERE, "out", "avr_fw.bin"), "rb").read()
cm = open(os.path.join(HERE, "out", "cm_fw.bin"), "rb").read()
config = zlib.compress(open(os.path.join(HERE, "samples", "config.txt"), "rb").read(), 9)
blob = random.Random(1234).randbytes(1024)          # "encrypted": bytes that look random (a stand-in for an AES-encrypted update)
sections = [("boot", boot), ("avr", avr), ("cm3", cm), ("config", config), ("rootfs", squash()), ("secure", blob)]

table_off = 32
pos = (table_off + 16 * len(sections) + 255) // 256 * 256
body = bytearray()
table = bytearray()
for name, data in sections:
    table += name.encode().ljust(8, b"\0") + struct.pack("<II", pos, len(data))
    body += b"\xff" * (pos - 32 - 16 * len(sections) - len(body)) + data
    pos += len(data)
    pad = (-pos) % 256
    body += b"\xff" * pad
    pos += pad
total = pos
head = b"ACMEFW1\0" + struct.pack("<HHIIII", 1, 2, total, table_off, len(sections), 0)
head += struct.pack("<I", sum(head) & 0xffffffff)
assert len(head) == 32
open(out, "wb").write(head + table + body)
