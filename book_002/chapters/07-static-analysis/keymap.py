#!/usr/bin/env python3
"""keymap.py ADDRESS... - the answer key for the case study's stripped curl: which function of the symbol build is at this address?

The `stripped` and `sym` builds contain the same machine code at the same addresses (the case study's README checks this), so
`nm` on the symbol build names the functions of the stripped one. Ghidra loads a position-independent program 0x100000 above its
file addresses, so an address from Ghidra (0x11e5b0) and one from nm or objdump (0x1e5b0) differ by that amount: this script
accepts either and says which it assumed. It is the *answer key*: use it after you have written your own hypothesis, not before.
"""
import bisect
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SYM = os.path.join(HERE, "..", "..", "case-study", "out", "sym", "src", "curl")
GHIDRA_BASE = 0x100000


def table():
    out = subprocess.run(["nm", "-S", "-n", "--defined-only", SYM], capture_output=True, text=True).stdout
    rows = []
    for line in out.splitlines():
        m = re.match(r"([0-9a-f]+) ([0-9a-f]+) [Tt] (\S+)", line)
        if m:
            rows.append((int(m.group(1), 16), int(m.group(2), 16), m.group(3)))
    return rows


def lookup(rows, addr):
    starts = [r[0] for r in rows]
    i = bisect.bisect_right(starts, addr) - 1
    if i >= 0 and rows[i][0] <= addr < rows[i][0] + max(rows[i][1], 1):
        return rows[i]
    return None


if __name__ == "__main__":
    rows = table()
    for arg in sys.argv[1:]:
        a = int(arg, 16)
        note = ""
        if a >= GHIDRA_BASE:
            a -= GHIDRA_BASE
            note = " (a Ghidra address: 0x100000 subtracted)"
        r = lookup(rows, a)
        print(f"{arg}: {r[2]} (nm: {r[0]:#x}, {r[1]} bytes){note}" if r else f"{arg}: no function there")
