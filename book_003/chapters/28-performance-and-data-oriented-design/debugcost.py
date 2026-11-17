#!/usr/bin/env python3
"""debugcost.py - the same sort, built in ReleaseFast and in Debug (section 28.2)."""
import os
import re
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))


def sort_us(exe):
    out = subprocess.run([os.path.join(HERE, "zig-out", "bin", exe), "clock"], capture_output=True, text=True, check=True).stdout
    return int(re.search(r"sort of 200000 u32 \((\w+) build\): min (\d+) us", out).group(2)), re.search(r"\((\w+) build\)", out).group(1)


fast, m1 = sort_us("perflab")
debug, m2 = sort_us("perflab_debug")
print(f"built as {m1} and as {m2}")
print(f"Debug is at least 3x slower than ReleaseFast on the sort: {debug >= 3 * fast}")
