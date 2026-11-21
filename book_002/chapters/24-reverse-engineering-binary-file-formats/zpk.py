#!/usr/bin/env python3
"""zpk.py - the specification of the ZPK format, as code: a strict parser and a builder (the chapter's §24.7 and §24.8).

    python3 zpk.py FILE.zpk            list the entries (name, method, sizes, time stamp)
    python3 zpk.py -x FILE.zpk DIR     list, then extract every entry into DIR

parse() raises ZpkError for anything the specification does not allow; a parser that accepts everything proves nothing."""
import os
import struct
import sys
import zlib


class ZpkError(Exception):
    pass


METHODS = {0: "stored", 1: "rle", 2: "deflate"}


def rle_pack(data):
    out = bytearray()
    i = 0
    while i < len(data):
        run = 1
        while i + run < len(data) and data[i + run] == data[i] and run < 255:
            run += 1
        out += bytes([run, data[i]])
        i += run
    return bytes(out)


def rle_unpack(stored):
    if len(stored) % 2:
        raise ZpkError("run-length data has odd length")
    out = bytearray()
    for i in range(0, len(stored), 2):
        if stored[i] == 0:
            raise ZpkError("run of length 0")
        out += bytes([stored[i + 1]]) * stored[i]
    return bytes(out)


def parse(blob):
    """-> (version, [dict(name, method, mtime, raw_len, stored_len, data)])"""
    if len(blob) < 16:
        raise ZpkError("shorter than the 16-byte header")
    if blob[:3] != b"ZPK":
        raise ZpkError("bad magic")
    version = blob[3]
    flags, count, total, crc = struct.unpack_from("<HHII", blob, 4)
    if version not in (1, 2):
        raise ZpkError(f"unknown version {version}")
    if flags != (1 if version == 2 else 0):
        raise ZpkError(f"flags {flags:#x} do not fit version {version}")
    if total != len(blob):
        raise ZpkError(f"total length says {total}, file has {len(blob)}")
    if zlib.crc32(blob[16:]) != crc:
        raise ZpkError("file checksum mismatch")
    pos, entries = 16, []
    for _ in range(count):
        if pos >= total:
            raise ZpkError("entry table runs past the end")
        nl = blob[pos]
        name = blob[pos + 1:pos + 1 + nl]
        pos += 1 + nl
        method = blob[pos]
        pos += 1
        mtime = None
        if version == 2:
            (mtime,) = struct.unpack_from("<I", blob, pos)
            pos += 4
        raw_len, stored_len = struct.unpack_from(">II", blob, pos)
        (ecrc,) = struct.unpack_from("<I", blob, pos + 8)
        pos += 12
        stored = blob[pos:pos + stored_len]
        if len(stored) != stored_len:
            raise ZpkError("stored data runs past the end")
        pos += stored_len
        if method == 0:
            data = stored
        elif method == 1:
            data = rle_unpack(stored)
        elif method == 2:
            data = zlib.decompress(stored)
        else:
            raise ZpkError(f"unknown method {method}")
        if len(data) != raw_len or zlib.crc32(data) != ecrc:
            raise ZpkError(f"entry {name!r}: length or checksum mismatch")
        entries.append(dict(name=name.decode("latin-1"), method=method, mtime=mtime, raw_len=raw_len,
                            stored_len=stored_len, data=data))
    if pos != total:
        raise ZpkError("bytes left over after the last entry")
    return version, entries


def build(files, version=1, mtime=1700000000):
    """files: [(name, bytes)] -> the bytes zpkw would write (methods 0 and 1 only)."""
    body = bytearray()
    for name, raw in files:
        packed = rle_pack(raw)
        method = 1 if len(packed) < len(raw) else 0
        data = packed if method else raw
        nb = name.encode("latin-1")
        body += bytes([len(nb)]) + nb + bytes([method])
        if version == 2:
            body += struct.pack("<I", mtime)
        body += struct.pack(">II", len(raw), len(data)) + struct.pack("<I", zlib.crc32(raw)) + data
    head = b"ZPK" + bytes([version]) + struct.pack("<HHII", 1 if version == 2 else 0, len(files), 16 + len(body), zlib.crc32(bytes(body)))
    return head + bytes(body)


def main(argv):
    extract = None
    if argv[0] == "-x":
        extract = argv[2]
        argv = argv[1:2]
    try:
        version, entries = parse(open(argv[0], "rb").read())
    except ZpkError as e:
        print(f"zpk: {argv[0]}: {e}")
        return 1
    print(f"ZPK version {version}, {len(entries)} entries")
    for e in entries:
        t = "" if e["mtime"] is None else f"  mtime {e['mtime']}"
        print(f"  {e['name']:<12} {METHODS[e['method']]:<8} raw {e['raw_len']:>4}  stored {e['stored_len']:>4}{t}")
    if extract:
        os.makedirs(extract, exist_ok=True)
        for e in entries:
            with open(os.path.join(extract, e["name"]), "wb") as f:
                f.write(e["data"])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
