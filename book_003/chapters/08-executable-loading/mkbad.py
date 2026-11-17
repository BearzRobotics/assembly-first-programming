#!/usr/bin/env python3
"""mkbad.py DIR - write deliberately broken copies of the chapter's guests into DIR, one defect each.  Every defect should be
refused by eload with a message that names it (the controls of section 8.4)."""
import os
import struct
import sys

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
raw = open("zig-out/bin/hello_raw", "rb").read()
dyn = open("out/hello_dyn", "rb").read()


def put(name, data):
    open(os.path.join(out, name), "wb").write(bytes(data))


def patched(data, off, fmt, value):
    b = bytearray(data)
    struct.pack_into(fmt, b, off, value)
    return b


put("empty", b"")
put("not-elf", b"this is a text file, not a program\n" * 4)
put("32-bit", patched(raw, 4, "B", 1))                 # EI_CLASS
put("big-endian", patched(raw, 5, "B", 2))             # EI_DATA
put("arm", patched(raw, 18, "<H", 183))                # e_machine = EM_AARCH64
put("object-file", patched(raw, 16, "<H", 1))          # e_type = ET_REL
put("truncated", raw[:400])                            # the program headers are there, the second segment's bytes are not
# the first PT_LOAD entry is at e_phoff = 64 + 56 (the first entry is PT_PHDR): vaddr is at +16, offset at +8
ph1 = 64 + 56
put("low-address", patched(raw, ph1 + 16, "<Q", 0x1000))
put("unaligned", patched(raw, ph1 + 16, "<Q", 0x400008))
ph2 = 64 + 2 * 56
put("shared-page", patched(patched(raw, ph2 + 16, "<Q", 0x4001fc), 24, "<Q", 0x4001fc))   # second segment moved into the first one's page
put("entry-in-data", patched(raw, 24, "<Q", 0x400010))  # e_entry inside the read-only segment
b = bytearray(dyn)
i = b.index(b"/lib64/ld-linux-x86-64.so.2")
b[i:i + 27] = b"/lib64/ld-linux-x86-64.so.X"
put("no-interpreter", b)
