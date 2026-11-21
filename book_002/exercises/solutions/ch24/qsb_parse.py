#!/usr/bin/env python3
"""qsb_parse.py FILE - a parser for the QSB format, written from the specification the reader recovered (Chapter 24, challenge).
Prints the items as an indented tree and checks the trailer."""
import sys
import zlib

TAGS = {1: "string", 2: "uint", 3: "list", 4: "bytes", 5: "bool"}


def varint(b, pos):
    n = shift = 0
    while True:
        c = b[pos]
        pos += 1
        n |= (c & 0x7F) << shift
        shift += 7
        if not c & 0x80:
            return n, pos


def items(b, pos, end, depth, out):
    while pos < end:
        tag = b[pos]
        n, pos = varint(b, pos + 1)
        v = b[pos:pos + n]
        pos += n
        ind = "  " * depth
        if tag == 3:
            out.append(f"{ind}list ({n} bytes)")
            items(v, 0, len(v), depth + 1, out)
        elif tag == 1:
            out.append(f"{ind}string {v.decode()!r}")
        elif tag == 2:
            out.append(f"{ind}uint {varint(v, 0)[0]}")
        elif tag == 4:
            out.append(f"{ind}bytes {v.hex()}")
        elif tag == 5:
            out.append(f"{ind}bool {bool(v[0])}")
        else:
            raise ValueError(f"unknown tag {tag}")
    return pos


def parse(b):
    if b[:6] != b"\xd7QSB\r\n":
        raise ValueError("bad magic")
    if b[6] != 3:
        raise ValueError("unknown version")
    if b[-6:-4] != bytes([0xFF, 4]):
        raise ValueError("no trailer")
    if zlib.adler32(b[:-6]).to_bytes(4, "little") != b[-4:]:
        raise ValueError("Adler-32 mismatch")
    out = []
    items(b[:-6], 7, len(b) - 6, 0, out)
    return out


if __name__ == "__main__":
    print("\n".join(parse(open(sys.argv[1], "rb").read())))
