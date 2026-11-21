#!/usr/bin/env python3
"""kvp2_scan.py - the challenge solution: which request types does a KVP server accept? For a session that said version V in its HELLO, send
every type 0x00-0xff once with an empty payload and report the types whose answer is not 'unknown request' (error 2). BYE (0x0f) would end the
session, so it is sent last. (HELLO, 0x01, and BYE are not scanned.) Run it for version 1 and version 2 and compare:  python3 kvp2_scan.py ./out/kvd2   (from the chapter directory)."""
import os
import sys

CH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "25-reverse-engineering-network-protocols")
sys.path.insert(0, CH)
import kvp
import probe


def scan(server, version):
    hello = kvp.encode(1, 1, b"KVP" + bytes([version]) + b"scan")
    types = [t for t in range(256) if t not in (0x01, 0x0F)]
    reqs = [hello] + [kvp.encode(t, 2 + i, b"") for i, t in enumerate(types)] + [kvp.encode(0x0F, 0)]
    (_, data, _), = probe.batch(server, reqs)
    answers = {}
    for rt, seq, payload in kvp.frames(data):
        if seq == 1:
            answers["welcome"] = rt
        elif 2 <= seq < 2 + len(types):
            answers[types[seq - 2]] = (rt, payload)
    return answers


def accepted(answers):
    return {t: a for t, a in answers.items() if t != "welcome" and not (a[0] == 0x8F and a[1][0] == 2)}


if __name__ == "__main__":
    server = sys.argv[1]
    for version in (1, 2):
        a = scan(server, version)
        acc = accepted(a)
        print(f"version {version}: accepted types " + " ".join(f"{t:#04x}" for t in sorted(acc)))
