"""A ZPK writer in Python (struct and zlib.crc32; nothing else)."""
import os
import struct
import sys
import zlib


def runs(raw):
    out = bytearray()
    i = 0
    while i < len(raw):
        j = i
        while j < len(raw) and raw[j] == raw[i] and j - i < 255:
            j += 1
        out += bytes([j - i, raw[i]])
        i = j
    return bytes(out)


def main(argv):
    version = 1
    if argv[:1] == ["-2"]:
        version, argv = 2, argv[1:]
    if len(argv) < 2:
        sys.stderr.write("usage: zpkw [-2] OUT FILE...\n")
        return 2
    out, inputs = argv[0], argv[1:]
    stamp = int(os.environ.get("ZPK_MTIME", "1700000000")) & 0xFFFFFFFF if os.environ.get("ZPK_MTIME", "x").isdigit() else 1700000000
    body = b""
    for path in inputs:
        try:
            raw = open(path, "rb").read()
        except OSError as e:
            sys.stderr.write(f"{path}: {e.strerror}\n")
            return 1
        name = os.path.basename(path).encode()
        if len(name) > 255:
            sys.stderr.write(f"zpkw: name too long: {name.decode()}\n")
            return 1
        packed = runs(raw)
        use = len(packed) < len(raw)
        stored = packed if use else raw
        entry = bytes([len(name)]) + name + bytes([1 if use else 0])
        if version == 2:
            entry += struct.pack("<I", stamp)
        entry += struct.pack(">II", len(raw), len(stored)) + struct.pack("<I", zlib.crc32(raw)) + stored
        body += entry
    header = b"ZPK" + bytes([version]) + struct.pack("<HHII", 1 if version == 2 else 0, len(inputs), 16 + len(body), zlib.crc32(body))
    with open(out, "wb") as f:
        f.write(header + body)
    return 0


sys.exit(main(sys.argv[1:]))
