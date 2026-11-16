#!/usr/bin/env python3
"""challenge-poison-fuzz.py SEED COUNT - random commands for challenge-poison.asm: adds, removals, poisoning, ticks, and junk."""
import random
import sys

rng = random.Random(int(sys.argv[1]))
n = 0
for _ in range(int(sys.argv[2])):
    k = rng.random()
    top = max(n, 1) + 2
    if k < 0.22:
        hp_max = rng.choice([1, 5, 12, 20, 40])
        print(f"a {rng.randrange(0, 5000)} {hp_max} {rng.randrange(0, hp_max + 1)} {rng.choice([1, 2, 5])}")
        n = min(n + 1, 64)
    elif k < 0.40:
        print(f"x {rng.randrange(0, top)}")
        n = max(n - 1, 0)
    elif k < 0.60:
        print(f"s {rng.randrange(0, top)}")
    elif k < 0.72:
        print("k")
    elif k < 0.80:
        print("h")
    elif k < 0.92:
        print("p")
    else:
        print(rng.choice(["", "s", "s 1 2", "s x", "k k", "t", "ks", "s  1 ", "x 99"]))
