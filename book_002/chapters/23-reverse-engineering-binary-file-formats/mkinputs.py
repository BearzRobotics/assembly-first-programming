#!/usr/bin/env python3
"""mkinputs.py DIR - write the small input files the chapter's archives are made from (deterministic)."""
import os
import sys

d = sys.argv[1]
os.makedirs(d, exist_ok=True)
files = {
    "tiny.txt": b"hi\n",
    "notes.txt": b"Reverse engineering a format is mostly patient comparison.\nChange one thing, write the file again, see what moved.\n",
    "runs.dat": b"A" * 40 + b"B" * 3 + b"C" * 300 + b"xyz",
    "empty.txt": b"",
    "mixed.bin": bytes(range(32)) + b"\x00" * 64 + bytes(range(200, 216)),
}
for name, data in files.items():
    with open(os.path.join(d, name), "wb") as f:
        f.write(data)
