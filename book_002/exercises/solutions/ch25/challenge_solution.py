#!/usr/bin/env python3
"""challenge_solution.py IMAGE - the solution of Chapter 25's independent challenge: take a firmware image of an unknown vendor apart.
Worked out by hand in challenge-findings.md; this script repeats it so that the checker can verify it.  Importable: analyse(bytes) -> dict."""
import gzip, re, struct, sys


def analyse(img):
    f = {"magic": img[:4]}
    # the numbers 0x0402 and 3 only make sense big-endian: read both ways and keep the one that fits the file
    be = struct.unpack(">HH", img[4:8]); le = struct.unpack("<HH", img[4:8])
    f["byteorder"] = "big" if be[1] < 16 and le[1] >= 16 else "little"
    ver, count = be if f["byteorder"] == "big" else le
    f["version"] = (ver >> 8, ver & 0xff)
    secs = []
    for i in range(count):
        kind, flags, off, ln = struct.unpack(">BBII", img[8 + 10 * i:18 + 10 * i])
        secs.append((kind, flags, img[off:off + ln]))
    f["kinds"] = [s[0] for s in secs]
    code = secs[0][2]
    f["code_arch"] = "AVR" if all(code[i:i + 2] == b"\x0c\x94" for i in range(0, 16, 4)) else "unknown"
    notes = gzip.decompress(secs[1][2]).decode()
    f["notes"] = notes
    key = 30 * count        # the release notes: "thirty times the number of table entries"
    f["key"] = key
    f["password"] = bytes(b ^ key for b in secs[2][2]).decode().split("=")[1].split("\n")[0]
    return f


if __name__ == "__main__":
    r = analyse(open(sys.argv[1], "rb").read())
    for k, v in r.items():
        print(f"{k}: {v!r}")
