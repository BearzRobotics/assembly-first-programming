#!/usr/bin/env python3
"""compare.py GUEST [ARGS...] - run GUEST directly and under eload, print what is the same and what differs (section 8.5)."""
import os
import subprocess
import sys

guest, args = sys.argv[1], sys.argv[2:]
env = dict(os.environ, LAB_ONE="1", LAB_TWO="two")
direct = subprocess.run([guest] + args, capture_output=True, text=True, env=env).stdout.splitlines()
loaded = subprocess.run(["zig-out/bin/eload", guest] + args, capture_output=True, text=True, env=env).stdout.splitlines()
same = [l for l in direct if l in loaded]
print("%d of %d lines are identical" % (len(same), len(direct)))
for l in direct:
    if l not in loaded:
        print("kernel:  " + l)
for l in loaded:
    if l not in direct:
        print("eload:   " + l)
