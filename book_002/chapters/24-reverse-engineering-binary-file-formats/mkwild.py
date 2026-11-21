#!/usr/bin/env python3
"""mkwild.py OUT - an archive 'found in the wild' for the challenge: version 2 entries with a third method (2 = zlib/deflate)
that the chapter's own writer never produces. The answer key for the extra method is this file."""
import struct
import sys
import zlib

def entry(name, data, method, mtime):
    raw = data
    stored = zlib.compress(data, 9) if method == 2 else data
    return (bytes([len(name)]) + name + bytes([method]) + struct.pack("<I", mtime) + struct.pack(">II", len(raw), len(stored))
            + struct.pack("<I", zlib.crc32(raw)) + stored)

body = (entry(b"readme.txt", b"This archive uses a method the writer does not know.\n" * 6, 2, 1700000123)
        + entry(b"plain.txt", b"stored as is\n", 0, 1700000456))
total = 16 + len(body)
head = b"ZPK" + bytes([2]) + struct.pack("<HHII", 1, 2, total, zlib.crc32(body))
open(sys.argv[1], "wb").write(head + body)
