#!/usr/bin/env python3
"""sglparse.py FILE - the reference parser for the SGL logger format (versions 1 to 4); see spec.md.

Prints one line per record, in file order:  t_us,channel,kind,value
  t_us     microseconds since 1970-01-01 UTC (the time of the record; a gap is stamped when it began)
  channel  the channel's name ("ch0", "ch1", ... in version 1, which has no names)
  kind     sample, marker or gap
  value    two decimals: the reading, the marker number, or the length of the gap in the file's time unit
A damaged file prints a message on standard error, nothing on standard output, and exits with status 3.
"""
import struct
import sys
import zlib
from decimal import Decimal

KIND = {0: "sample", 1: "marker", 2: "gap"}


class Bad(Exception):
    pass


def need(data, pos, n, what):
    if pos + n > len(data):
        raise Bad(f"truncated: {what} needs {n} bytes at offset {pos}, the file has {len(data)}")
    return data[pos:pos + n]


def varint(buf, pos):
    n = shift = 0
    while True:
        if pos >= len(buf):
            raise Bad("truncated: a varint runs past the end of the data")
        b = buf[pos]
        pos += 1
        n |= (b & 0x7F) << shift
        shift += 7
        if not b & 0x80:
            return n, pos


def unzigzag(n):
    return (n >> 1) ^ -(n & 1)


def fmt_scaled(n, scale):
    return f"{Decimal(n).scaleb(-scale):.2f}"


def records_v1_v2(data, pos, count, names, floats):
    rows, t = [], 0
    for _ in range(count):
        dt, ch, kind, raw = struct.unpack("<HBBi" if not floats else "<HBBf", need(data, pos, 8, "a record"))
        pos += 8
        if kind not in KIND:
            raise Bad(f"unknown record kind {kind}")
        if ch >= len(names):
            raise Bad(f"record for channel {ch}, the file has {len(names)}")
        t += dt
        if kind == 0:
            val = f"{raw:.2f}" if floats else fmt_scaled(raw, 2)
        else:
            val = f"{float(raw):.2f}"
        rows.append((t, ch, kind, val))
        if kind == 2:
            t += int(raw)
    return rows, pos


def parse(data):
    if data[:4] != b"SGL\x1a":
        raise Bad("not an SGL file (bad magic)")
    version, flags = need(data, 4, 2, "the version and flags")
    if version == 1:
        count, base_s = struct.unpack("<HI", need(data, 6, 6, "the header"))
        names = [f"ch{i}" for i in range(256)]
        rows, pos = records_v1_v2(data, 12, count, names, False)
        if pos != len(data):
            raise Bad(f"{len(data) - pos} bytes after the last record")
        return [(base_s * 10**6 + t * 1000, names[c], KIND[k], v) for t, c, k, v in rows]
    if version == 2:
        nchan = need(data, 6, 1, "the header")[0]
        base_s, count = struct.unpack("<II", need(data, 8, 8, "the header"))
        pos, names = 16, []
        for _ in range(nchan):
            n = need(data, pos, 1, "a channel name")[0]
            names.append(need(data, pos + 1, n, "a channel name").decode())
            pos += n + 2                                           # length byte, name, unit byte
        rows, pos = records_v1_v2(data, pos, count, names, bool(flags & 1))
        stored = struct.unpack("<I", need(data, pos, 4, "the checksum"))[0]
        if pos + 4 != len(data):
            raise Bad(f"{len(data) - pos - 4} bytes after the checksum")
        if zlib.crc32(data[:pos]) & 0xFFFFFFFF != stored:
            raise Bad("crc mismatch: the file is damaged")
        return [(base_s * 10**6 + t * 1000, names[c], KIND[k], v) for t, c, k, v in rows]
    if version in (3, 4):
        pos, meta, chans, payload, tick_us = 6, None, None, None, 1000
        while True:
            tag = need(data, pos, 4, "a chunk tag")
            (n,) = struct.unpack("<I", need(data, pos + 4, 4, "a chunk length"))
            body = need(data, pos + 8, n, f"the {tag!r} chunk")
            if tag == b"CRCS":
                if n != 4:
                    raise Bad("bad CRCS chunk")
                if pos + 8 + n != len(data):
                    raise Bad("bytes after the CRCS chunk")
                if zlib.crc32(data[:pos]) & 0xFFFFFFFF != struct.unpack("<I", body)[0]:
                    raise Bad("crc mismatch: the file is damaged")
                break
            if tag == b"META":
                meta = struct.unpack("<QII", body)
            elif tag == b"CHAN":
                chans, p = [], 1
                for _ in range(body[0]):
                    ln = body[p]
                    chans.append((body[p + 1:p + 1 + ln].decode(), body[p + 1 + ln], body[p + 2 + ln]))
                    p += ln + 3
            elif tag == b"TICK" and version == 4:
                (tick_us,) = struct.unpack("<I", body)
            elif tag == b"DATA":
                payload = zlib.decompress(body) if flags & 1 else body
            pos += 8 + n                                          # any other chunk (NOTE, XTRA...) is skipped
        if meta is None or chans is None or payload is None:
            raise Bad("a META, CHAN or DATA chunk is missing")
        base_ms, count, _ = meta
        out, t, p, prev = [], 0, 0, {}
        for _ in range(count):
            dt, p = varint(payload, p)
            ch, p = varint(payload, p)
            kind, p = varint(payload, p)
            z, p = varint(payload, p)
            v = unzigzag(z)
            if kind not in KIND or ch >= len(chans):
                raise Bad("bad record")
            t += dt
            if kind == 0:
                if version == 4:
                    v += prev.get(ch, 0)
                    prev[ch] = v
                val = fmt_scaled(v, chans[ch][2])
            else:
                val = f"{float(v):.2f}"
            out.append((base_ms * 1000 + t * tick_us, chans[ch][0], KIND[kind], val))
            if kind == 2:
                t += v
        if p != len(payload):
            raise Bad("bytes left over in the DATA chunk")
        return out
    raise Bad(f"unknown version {version}")


def main():
    try:
        rows = parse(open(sys.argv[1], "rb").read())
    except Bad as e:
        sys.stderr.write(f"sglparse: {e}\n")
        return 3
    sys.stdout.write("".join(f"{t},{c},{k},{v}\n" for t, c, k, v in rows))
    return 0


if __name__ == "__main__":
    sys.exit(main())
