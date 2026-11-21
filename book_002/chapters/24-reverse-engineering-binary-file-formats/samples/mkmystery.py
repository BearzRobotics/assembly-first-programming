#!/usr/bin/env python3
"""mkmystery.py DIR - writes the independent challenge's files, mystery1.qsb and mystery2.qsb (the answer key of Chapter 24's challenge).

QSB ("quick structured blob") is invented for this book:
  magic       d7 'Q' 'S' 'B' 0d 0a       (the high bit and the CR LF catch text-mode damage, as PNG's signature does)
  version     u8, 3
  items       a sequence of  tag (u8), length (LEB128 varint), value (length bytes)
                tag 1 string (UTF-8)   tag 2 unsigned integer (the value is a LEB128 varint)   tag 3 list (the value is more items)
                tag 4 bytes            tag 5 boolean (one byte, 0 or 1)
  trailer     tag 0xff, length 4, Adler-32 (u32 little endian) of every byte before the trailer's tag"""
import os
import sys
import zlib


def varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        out.append(b | (0x80 if n else 0))
        if not n:
            return bytes(out)


def item(tag, value):
    return bytes([tag]) + varint(len(value)) + value


def s(text): return item(1, text.encode())
def u(n): return item(2, varint(n))
def lst(*items): return item(3, b"".join(items))
def raw(b): return item(4, b)
def flag(x): return item(5, bytes([1 if x else 0]))


def file(*items):
    body = b"\xd7QSB\r\n" + bytes([3]) + b"".join(items)
    return body + bytes([0xFF, 4]) + (zlib.adler32(body)).to_bytes(4, "little")


d = sys.argv[1]
os.makedirs(d, exist_ok=True)
open(os.path.join(d, "mystery1.qsb"), "wb").write(file(
    s("sensor-7"), u(300), flag(True),
    lst(s("lat"), u(52), s("lon"), u(13)),
    raw(bytes([0xDE, 0xAD, 0xBE, 0xEF])),
    lst(lst(u(1), u(2)), lst(u(3)), s("end of list é")),
))
open(os.path.join(d, "mystery2.qsb"), "wb").write(file(
    s("x"), u(0), u(127), u(128), u(16384), flag(False), raw(b""), lst(),
))
