#!/usr/bin/env python3
"""challenge-decode.py - the independent challenge of Chapter 10: decode samples/cipher.hex.
Recovered from the stripped program:  for byte c at position i of the line,  out = rotl8(c ^ K[i % 8], i % 3 + 1)  printed as %02x."""
import sys

K = bytes([0x5A, 0x11, 0xC3, 0x7E, 0x08, 0xF2, 0x39, 0xA4])      # eight bytes at 0x402010 in .rodata


def rotl8(v, n):
    return ((v << n) | (v >> (8 - n))) & 0xFF


def rotr8(v, n):
    return ((v >> n) | (v << (8 - n))) & 0xFF


def decode(hexstr):
    data = bytes.fromhex(hexstr.strip())
    return bytes(rotr8(b, i % 3 + 1) ^ K[i % 8] for i, b in enumerate(data)).decode()


if __name__ == "__main__":
    print(decode(sys.stdin.read() if len(sys.argv) < 2 else open(sys.argv[1]).read()))
