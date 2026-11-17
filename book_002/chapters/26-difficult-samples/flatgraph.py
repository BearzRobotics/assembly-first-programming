#!/usr/bin/env python3
"""flatgraph.py - run flat under gdb (states.gdb) for a list of inputs, and print the edges between states that the runs show, and the states never seen."""
import subprocess
INPUTS = ["", "a", "1", "a1", "9z", "ab cd", "7" * 40, "x" * 120, "!"]
edges, seen = set(), set()
for t in INPUTS:
    out = subprocess.run(["gdb", "-q", "-batch", "-x", "states.gdb", "--args", "out/flat", t], capture_output=True, text=True, timeout=60).stdout
    seq = [int(l.split()[1]) for l in out.splitlines() if l.startswith("state ")]
    seen.update(seq); edges.update(zip(seq, seq[1:]))
print("edges:", " ".join(f"{a}->{b}" for a, b in sorted(edges)))
print("states never seen:", sorted(set(range(10)) - seen))
