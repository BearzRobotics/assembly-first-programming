#!/usr/bin/env python3
"""fuzz_bits.py SEED COUNT - COUNT random commands for bits.asm. The sets grow past one, two, and four words, so inserting
and deleting bits has to carry across word boundaries; A and B are brought to the same length before each combine."""
import random
import sys

r = random.Random(int(sys.argv[1]))
count = int(sys.argv[2])
length = {"A": 0, "B": 0}
out = []

while len(out) < count:
    k = r.random()
    s = r.choice("AB")
    n = length[s]
    if k < 0.28 or n == 0 and k < 0.9:
        out.append(f"p {s} {r.randint(0, 1)}"); length[s] += 1
    elif k < 0.42:
        i = r.randint(0, n) if r.random() < 0.9 else r.randint(0, n + 3)
        out.append(f"i {s} {i} {r.randint(0, 1)}")
        if i <= n:
            length[s] += 1
    elif k < 0.56:
        i = r.randint(0, max(n - 1, 0)) if r.random() < 0.9 else r.randint(0, n + 3)
        out.append(f"d {s} {i}")
        if i < n:
            length[s] -= 1
    elif k < 0.64:
        out.append(f"{r.choice('scg')} {s} {r.randint(0, n + 2)}")
    elif k < 0.70:
        out.append(f"t {s} {r.randint(0, n + 2)}")
    elif k < 0.76:
        out.append(f"n {s} {r.randint(0, n + 2)}")
    elif k < 0.80:
        out.append(f"k {s}")
    elif k < 0.86:
        out.append(f"w {s}")
    elif k < 0.97:
        # bring the shorter set up to the longer one's length, then combine and show the result
        while length["A"] != length["B"]:
            t = "A" if length["A"] < length["B"] else "B"
            out.append(f"p {t} {r.randint(0, 1)}"); length[t] += 1
        out.append(r.choice("oxm")); out.append("w C")
    else:
        out.append(r.choice(["p A 2", "i A 0 5", "x", "p", "w Z", "s A", "k", "n A", "t A x", "i A 1", "q A 1"]))
print("\n".join(out[:count]))
