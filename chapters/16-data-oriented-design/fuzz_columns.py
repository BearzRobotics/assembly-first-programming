#!/usr/bin/env python3
"""fuzz_columns.py SEED COUNT - COUNT random commands for columns.asm: mostly valid, some malformed. Same seed, same input."""
import random
import sys

rng = random.Random(int(sys.argv[1]))
for _ in range(int(sys.argv[2])):
    k = rng.random()
    if k < 0.30:
        hp_max = rng.choice([1, 5, 12, 20, 65535, rng.randrange(0, 70000)])
        hp_cur = rng.choice([0, hp_max, rng.randrange(0, 70000), max(hp_max - 1, 0)])
        print(f"a {rng.choice([0, 1, 100, 16777215, 16777216, rng.randrange(0, 20000000)])} {hp_max} {hp_cur} {rng.choice([0, 1, 2, 20, 255, 256])}")
    elif k < 0.45:
        print(f"x {rng.randrange(0, 70)}")
    elif k < 0.60:
        print("h")
    elif k < 0.70:
        print("t")
    elif k < 0.85:
        print("p")
    else:
        print(rng.choice(["", "q", "a", "a 1 2 3", "a 1 2 3 4 5", "x", "x 1 2", "x a", "h h", "ax 1", "a1 2 3 4", "a  7   9  9  2 ",
                          "x 4294967296", "a 99999999999 1 1 1", "p ", "x -1", "A 1 2 3 4"]))
