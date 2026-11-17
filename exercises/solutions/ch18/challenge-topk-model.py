#!/usr/bin/env python3
"""challenge-topk-model.py - the model for challenge-topk.asm: no heap at all, just the K largest by sorting."""
import sys
k, seen, vals = 3, 0, []
out = []
for line in sys.stdin.read().split("\n")[:-1]:
    c = line[:1]
    if line == "t":
        out.append(f"top {min(len(vals), k)} of {seen} seen:" + "".join(" " + str(v) for v in sorted(vals, reverse=True)[:k]))
    elif c in ("k", "a") and len(line) >= 3 and line[1] == " " and line[2:].isascii() and line[2:].isdigit() and int(line[2:]) <= 4294967295:
        n = int(line[2:])
        if c == "a":
            seen += 1
            vals.append(n)
            vals = sorted(vals, reverse=True)[:k]
        elif 1 <= n <= 1000000:
            k, seen, vals = n, 0, []
        else:
            out.append("bad arguments")
    elif c in ("k", "a"):
        out.append("bad arguments")
    else:
        out.append("unknown command")
print("\n".join(out))
