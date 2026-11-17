#!/usr/bin/env python3
"""mkimage2.py OUT - the independent challenge's image (the answer key of section 25.9; do not read before you have tried).
A second vendor ("NOVA") with a different layout, all numbers BIG-endian:
  magic "NOVA" | version u16 | count u16 | table of count entries { kind u8 | flags u8 | offset u32 | length u32 }   (10 bytes each)
  kind 1 = code (the AVR firmware of the chapter), kind 2 = text compressed with gzip, kind 3 = data, every byte XORed with one key.
The key is stated in the release notes, which are in the gzip section."""
import gzip, os, struct, sys
HERE = os.path.dirname(os.path.abspath(__file__))
code = open(os.path.join(HERE, "..", "out", "avr_fw.bin"), "rb").read()
notes = b"NOVA release notes 4.2\nThe data section is masked with a single byte: thirty times the number of table entries.\n"
key = 30 * 3
data = bytes(b ^ key for b in b"maintenance-password=ember-37\nbuild=4.2.0\n")
secs = [(1, 0, code), (2, 1, gzip.compress(notes, 9, mtime=0)), (3, 0, data)]
off = 8 + 10 * len(secs)
head = b"NOVA" + struct.pack(">HH", 0x0402, len(secs)); body = b""
for kind, fl, d in secs:
    head += struct.pack(">BBII", kind, fl, off + len(body), len(d)); body += d
open(sys.argv[1], "wb").write(head + body)
