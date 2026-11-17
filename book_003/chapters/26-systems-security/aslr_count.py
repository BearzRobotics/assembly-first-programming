#!/usr/bin/env python3
"""aslr_count.py PROGRAM [N]: run the program N times (default 20), with and without address-space randomization, and count the
distinct values of each address it prints."""
import subprocess
import sys

prog = sys.argv[1]
n = int(sys.argv[2]) if len(sys.argv) > 2 else 20


def distinct(cmd):
    seen = {}
    for _ in range(n):
        out = subprocess.run(cmd, capture_output=True, text=True, check=True).stdout
        for line in out.strip().split("\n"):
            k, v = line.split()
            seen.setdefault(k, set()).add(v)
    return {k: len(v) for k, v in seen.items()}


with_aslr = distinct([prog])
without = distinct(["setarch", "-R", prog])
print(f"{n} runs of {prog.split('/')[-1]}: distinct values of each address")
print(f"{'':8}{'with ASLR':>10}{'setarch -R':>12}")
for k in with_aslr:
    print(f"{k:8}{with_aslr[k]:>10}{without[k]:>12}")
