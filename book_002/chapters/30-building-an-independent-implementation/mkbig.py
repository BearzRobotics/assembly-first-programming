#!/usr/bin/env python3 -I
"""mkbig.py OUT - a 300-line table (words and numbers) with one NUL byte hidden in line 217; the input of exercise 3."""
import random
import sys

rng = random.Random(30)
words = ["bolt", "nut", "washer", "gasket", "pin", "clip", "rivet", "screw"]
lines = []
for i in range(300):
    lines.append("\t".join([rng.choice(words), str(rng.randint(-50, 5000)), rng.choice(words) + str(i)]))
lines[216] = lines[216][:6] + "\0" + lines[216][6:]
open(sys.argv[1], "wb").write(("\n".join(lines) + "\n").encode())
