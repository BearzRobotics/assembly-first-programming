#!/usr/bin/env python3
"""sampleprof.py - run `perflab hot`, then name every sampled instruction address after the function that contains it.

The sampler (src/hotlab.zig) records one instruction address per millisecond of CPU time. Here each address is looked up in
the symbol table (`nm -n`): the function with the greatest start address not above it owns the sample.
"""
import bisect
import collections
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
EXE = os.path.join(HERE, "zig-out", "bin", "perflab")


def symbols(exe):
    out = subprocess.run(["nm", "-n", "--defined-only", exe], capture_output=True, text=True, check=True).stdout
    syms = []
    for line in out.splitlines():
        parts = line.split()
        if len(parts) == 3 and parts[1] in "tTwW":
            syms.append((int(parts[0], 16), parts[2]))
    return syms


def main():
    raw = subprocess.run([EXE, "hot"], capture_output=True, text=True, check=True).stdout.split()
    addrs = [int(a, 16) for a in raw]
    syms = symbols(EXE)
    starts = [s[0] for s in syms]
    count = collections.Counter()
    for a in addrs:
        i = bisect.bisect_right(starts, a) - 1
        count[syms[i][1] if i >= 0 else "?"] += 1
    total = len(addrs)
    print(f"{total} samples (one per millisecond of CPU time)")
    for name, n in count.most_common():
        print(f"  {name:<14} {100.0 * n / total:5.1f}%")
    top = count.most_common(1)[0]
    share = top[1] / total
    print(f"the function that was given 90% of the work got the most samples: {top[0] == 'hotlab.heavy'}")
    print(f"... and at least 70% of them: {share >= 0.70}")
    print(f"the 1% function got fewer than 5% of them: {count.get('hotlab.light', 0) / total < 0.05}")


if __name__ == "__main__":
    main()
