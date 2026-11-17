#!/usr/bin/env python3
"""richhdr.py FILE - find and decode the "Rich" header (Chapter 15, section on files built by Microsoft's linker).

The Rich header sits between the DOS stub and the PE header: the XOR-masked marker "DanS", three zero dwords, then pairs
(comp.id, use count) and the marker "Rich" followed by the mask. comp.id = (product id << 16) | build number.
Microsoft's linker writes it; MinGW's and lld's do not. Reading it needs only struct.
"""
import struct
import sys


def rich(d):
    pe = struct.unpack_from("<I", d, 0x3C)[0]
    end = d.find(b"Rich", 0x40, pe)
    if end < 0:
        return None
    key = struct.unpack_from("<I", d, end + 4)[0]
    words = [w ^ key for w in struct.unpack_from("<%dI" % ((end - 0x80) // 4), d, 0x80)]
    if b"DanS" != struct.pack("<I", words[0]):
        return None
    body = words[4:]                      # skip DanS and the three zero dwords
    return end, key, [(c >> 16, c & 0xFFFF, n) for c, n in zip(body[0::2], body[1::2])]


def main():
    d = open(sys.argv[1], "rb").read()
    r = rich(d)
    if r is None:
        print("no Rich header")
        return
    end, key, entries = r
    print("Rich header: 'Rich' marker at 0x%x, mask 0x%08x, %d entries, %d object files counted" % (end, key, len(entries), sum(n for _, _, n in entries)))
    for prod, build, n in entries[:6]:
        print("  product id 0x%04x build %d used %d times" % (prod, build, n))


if __name__ == "__main__":
    main()
