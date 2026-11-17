#!/usr/bin/env python3
"""compare.py - how many instructions does each build spend on the same function? (Chapter 22)
   compare.py FUNCTION...     one row per build, one column per function; a function missing from a build is shown as '-'"""
import subprocess, sys

BUILDS = ["out/linux/wcount-clang", "out/linux/wcount-gcc", "out/windows/wcount-clang.exe", "out/windows/wcount-gcc.exe"]


def instructions(binary, func):
    out = subprocess.run(["./show.sh", binary, func], capture_output=True, text=True).stdout
    return len([l for l in out.split("\n") if l.strip()])


funcs = sys.argv[1:]
print(f"{'build':<32}" + "".join(f"{f:>16}" for f in funcs))
for b in BUILDS:
    row = []
    for f in funcs:
        n = instructions(b, f)
        row.append(str(n) if n else "-")
    print(f"{b:<32}" + "".join(f"{r:>16}" for r in row))
