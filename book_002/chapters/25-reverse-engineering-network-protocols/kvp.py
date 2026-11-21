#!/usr/bin/env python3
"""kvp.py - the specification of the KVP protocol, as code: framing, checksum, the message types, and a decoder for recproxy.py logs.

    python3 kvp.py decode LOG      one line per frame, in the order the bytes crossed

It is the executable form of the table in Chapter 25 (§25.9); kvpclient.py and kvpserver.py are built from it."""
import ast
import struct
import sys

REQUESTS = {0x01: "HELLO", 0x02: "SET", 0x03: "GET", 0x04: "DEL", 0x05: "LIST", 0x0F: "BYE"}
RESPONSES = {0x80: "OK", 0x81: "WELCOME", 0x82: "VALUE", 0x83: "NOTFOUND", 0x84: "LISTING", 0x8F: "ERROR"}
NAMES = {**REQUESTS, **RESPONSES}
ERRORS = {1: "bad checksum", 2: "unknown request", 3: "value too long", 4: "hello first", 5: "bad hello", 6: "bad payload", 7: "store full"}
MAX_VALUE, MAX_KEYS, MAX_PAYLOAD = 64, 8, 1024


class KvpError(Exception):
    pass


def checksum(data):
    return sum(data) & 0xFF


def encode(msg_type, seq, payload=b""):
    head = struct.pack(">BBH", msg_type, seq, len(payload)) + payload
    return head + bytes([checksum(head)])


def frames(data):
    """Split a byte string into frames -> [(type, seq, payload)]; raises KvpError for a bad checksum or a cut-off frame."""
    out, pos = [], 0
    while pos < len(data):
        if pos + 4 > len(data):
            raise KvpError("cut-off header")
        t, seq, n = struct.unpack_from(">BBH", data, pos)
        end = pos + 4 + n
        if end + 1 > len(data):
            raise KvpError("cut-off frame")
        if checksum(data[pos:end]) != data[end]:
            raise KvpError("bad checksum")
        out.append((t, seq, data[pos + 4:end]))
        pos = end + 1
    return out


def describe(t, payload):
    name = NAMES.get(t, f"type {t:#04x}")
    if t == 0x01:
        return f"{name}: magic {payload[:3].decode()!r}, version {payload[3]}, name {payload[4:].decode()!r}"
    if t == 0x81:
        sid, mx = struct.unpack(">IH", payload)
        return f"{name}: session {sid:#010x}, max value {mx}"
    if t == 0x02:
        kl = payload[0]
        return f"{name}: key {payload[1:1 + kl].decode()!r}, value {payload[1 + kl:].decode()!r}"
    if t in (0x03, 0x04):
        return f"{name}: key {payload.decode()!r}"
    if t == 0x82:
        return f"{name}: {payload.decode()!r}"
    if t == 0x84:
        count, pos, keys = struct.unpack_from(">H", payload)[0], 2, []
        for _ in range(count):
            keys.append(payload[pos + 1:pos + 1 + payload[pos]].decode())
            pos += 1 + payload[pos]
        return f"{name}: {count} keys {keys}"
    if t == 0x8F:
        return f"{name}: code {payload[0]}, {payload[1:].decode()!r}"
    return name


def decode_log(path):
    lines = []
    for line in open(path):
        tag, _n, rest = line.split(" ", 2)
        for t, seq, payload in frames(ast.literal_eval(rest.strip())):
            lines.append(f"{tag} seq {seq:>2}  {describe(t, payload)}")
    return lines


if __name__ == "__main__" and sys.argv[1:2] == ["decode"]:
    print("\n".join(decode_log(sys.argv[2])))
