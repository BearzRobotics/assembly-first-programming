#!/usr/bin/env python3
"""fuzz_sorts.py SEED COUNT - COUNT random command lines for sorts.asm: every command, many shapes of input
(random, sorted, reversed, all equal, few distinct values, values near the top of the 32-bit range, empty), plus bad input."""
import random
import sys

r = random.Random(int(sys.argv[1]))
count = int(sys.argv[2])


def numbers(maxv):
    n = r.choice([0, 1, 2, 3, 5, 11, 12, 13, 14, 20, 50, 200, r.randint(0, 600)])
    shape = r.choice(["random", "sorted", "reversed", "equal", "few", "organ"])
    if shape == "random":
        a = [r.randint(0, maxv) for _ in range(n)]
    elif shape == "sorted":
        a = sorted(r.randint(0, maxv) for _ in range(n))
    elif shape == "reversed":
        a = sorted((r.randint(0, maxv) for _ in range(n)), reverse=True)
    elif shape == "equal":
        a = [r.randint(0, maxv)] * n
    elif shape == "few":
        vals = [r.randint(0, maxv) for _ in range(3)]
        a = [r.choice(vals) for _ in range(n)]
    else:  # organ pipe: up then down
        a = sorted(r.randint(0, maxv) for _ in range(n))
        a = a[::2] + a[1::2][::-1]
    return a


for _ in range(count):
    k = r.random()
    if k < 0.04:
        print(r.choice(["x 1 2", "i 1 b 2", "q -5", "m 4294967296", "h 256", "c 300 1", "l", "Z", "q 1  2   3"]))
        continue
    cmd = r.choice("iqnkmchl")
    if cmd in "ch":
        a = numbers(255)
    elif cmd == "n":
        a = numbers(r.choice([9, 1000, 4294967295]))[:150]   # the naive sort recurses n deep on bad input; keep it modest
    else:
        a = numbers(r.choice([9, 1000, 4294967295]))
    if cmd == "l":
        a = sorted(a)
        key = r.choice(a) if a and r.random() < 0.6 else r.randint(0, 1000)
        a = [key] + a
    print(cmd + "".join(f" {v}" for v in a))
