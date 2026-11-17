#!/usr/bin/env python3
"""mkdata.py DIR - write the input files and configuration files of Chapter 32 (deterministic)."""
import os
import sys

d = sys.argv[1]
os.makedirs(d, exist_ok=True)


def w(name, text):
    with open(os.path.join(d, name), "w") as f:
        f.write(text)


# 40 response times in ms, a linear congruential sequence (no random module: the same on every machine)
x, rt = 12345, []
for _ in range(40):
    x = (x * 1103515245 + 12345) % 2147483648
    rt.append(20 + (x >> 8) % 160)
w("latency.txt", "# response times, ms\n" + "".join(f"{v}\n" for v in rt))

# bucket edges and awkward lines: exact multiples of 10, negative numbers, a comment, a blank line, text, nan, inf, a very long line
w("edges.txt", "0\n10\n19.99\n20\n-5\n-10\n# a comment\n\n7\nabc\nnan\ninf\n12abc\n" + "9" * 130 + "\n20.0\n")
w("clean.txt", "5\n15\n15\n25\n25\n25\n35\n")
w("mostly-bad.txt", "1\nx\ny\n2\nz\n")
w("empty.txt", "")
w("one.conf", "# configuration for the examples\nwidth = 25\nmax_bar=20\nfill=*\ncolour=red\n")
w("two.conf", "width=50\nmax_bad=60\n")
w("home.conf", "width=5\nfill=+\n")
