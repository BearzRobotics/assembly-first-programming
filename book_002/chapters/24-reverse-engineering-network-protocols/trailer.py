#!/usr/bin/env python3
"""trailer.py LOG - the last byte of every frame in a recproxy.py log: which simple function of the other bytes is it?
Splits each message by the length field (the hypothesis of §24.4: bytes 2-3, big endian, count the payload), then tests
three hypotheses on the frame's other bytes: the sum modulo 256, the xor of all bytes, and the two's complement of the sum."""
import ast
import sys

hyps = {
    "sum mod 256": lambda b: sum(b) & 0xFF,
    "xor of the bytes": lambda b: __import__("functools").reduce(lambda a, c: a ^ c, b, 0),
    "(-sum) mod 256": lambda b: (-sum(b)) & 0xFF,
}
total = 0
hits = {k: 0 for k in hyps}
for line in open(sys.argv[1]):
    tag, _n, rest = line.split(" ", 2)
    data = ast.literal_eval(rest.strip())
    pos = 0
    while pos < len(data):
        n = (data[pos + 2] << 8) | data[pos + 3]
        end = pos + 4 + n
        frame, last = data[pos:end], data[end]
        total += 1
        for k, fn in hyps.items():
            hits[k] += fn(frame) == last
        pos = end + 1
print(f"{total} frames")
for k, v in hits.items():
    print(f"  {k:<18} matches {v} of {total}")
