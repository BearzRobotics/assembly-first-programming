#!/usr/bin/env python3
"""wasmdump.py FILE.wasm: read the outline of a WebAssembly module by hand (WebAssembly core specification, "Binary Format").
A module is the 8 bytes 00 61 73 6d 01 00 00 00 followed by sections: one byte id, a LEB128 size, the content."""
import sys

NAMES = {0: "custom", 1: "type", 2: "import", 3: "function", 4: "table", 5: "memory", 6: "global", 7: "export", 8: "start", 9: "element",
         10: "code", 11: "data", 12: "data count", 13: "tag"}
data = open(sys.argv[1], "rb").read()
print("magic %s  version %d" % (data[:4].hex(), int.from_bytes(data[4:8], "little")))


def leb(pos):
    v = shift = 0
    while True:
        b = data[pos]
        pos += 1
        v |= (b & 0x7F) << shift
        shift += 7
        if not b & 0x80:
            return v, pos


pos = 8
while pos < len(data):
    sid = data[pos]
    size, start = leb(pos + 1)
    count = leb(start)[0] if sid not in (0, 8) else None
    print("section %2d %-10s at %#06x, %3d bytes%s" % (sid, NAMES.get(sid, "?"), pos, size, "" if count is None else ", %d entries" % count))
    pos = start + size
