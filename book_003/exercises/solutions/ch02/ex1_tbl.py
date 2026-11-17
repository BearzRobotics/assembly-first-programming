#!/usr/bin/env python3
"""Exercise 1: read the Linux x86-64 system-call numbers from the cached table (reference/manuals/vendor/syscall_64.tbl)."""
import os, sys
tbl = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "..", "reference", "manuals", "vendor", "syscall_64.tbl")
want = sys.argv[1:] or ["write", "getpid", "openat", "exit_group"]
nums = {}
for line in open(tbl):
    f = line.split()
    if len(f) >= 3 and not line.startswith("#") and f[1] in ("common", "64"):
        nums.setdefault(f[2], int(f[0]))
print(", ".join(f"{n} = {nums[n]}" for n in want))
