#!/usr/bin/env python3
"""fuzz_zc.py [N] [--control]: differential test of zc against the independent model in gen_prog.py.

For each seed: generate a program and the output the model says it must print, compile it with zc (plain and with -O), run both
executables and compare. With --control the same test runs against `zc-buggy` (built with -Dbug_swap_sub=true) and must FAIL."""
import sys

import gen_prog
import tlrun

n = int(next((a for a in sys.argv[1:] if a.isdigit()), 400))
control = "--control" in sys.argv
zc = "zc-buggy" if control else "zc"
bad = checked = 0
for seed in range(1, n + 1):
    got = gen_prog.make(seed)
    if got is None:
        continue
    src, expect = got
    for flags in ((), ("-O",)):
        checked += 1
        try:
            status, out = tlrun.run(src, flags, zc)
        except Exception as e:                       # a compile or link failure is a failure too
            status, out = -1, f"build failed: {e}"
        if status != 0 or out != expect:
            bad += 1
            if bad <= 3:
                print(f"seed {seed} {' '.join(flags) or '(no flags)'}: exit {status}; expected {expect.split()[:5]}... got {out.split()[:5]}...")
print(f"{checked} compilations of {n} programs, {bad} wrong")
if control:
    sys.exit(0 if bad > 0 else 1)      # the control passes only when the test noticed the bug
sys.exit(1 if bad else 0)
