#!/usr/bin/env python3
"""fixlist.py README.md - re-aim every <!-- listing: FILE:A-B --> marker at the lines where its fenced block really is in FILE."""
import re, sys, os
path = sys.argv[1]
os.chdir(os.path.dirname(os.path.abspath(path)))
t = open(os.path.basename(path)).read().split("\n")
for i, l in enumerate(t):
    m = re.match(r"<!-- listing: ([^:]+):(\d+)-(\d+) -->$", l)
    if not m: continue
    j = i + 2
    block = []
    while not t[j].startswith("```"): block.append(t[j].rstrip()); j += 1
    if not block: continue   # an empty block is waiting for fillruns.py: keep its range
    src = [x.rstrip() for x in open(m.group(1)).read().split("\n")]
    for a in range(len(src) - len(block) + 1):
        if src[a:a + len(block)] == block:
            t[i] = f"<!-- listing: {m.group(1)}:{a + 1}-{a + len(block)} -->"; break
    else: print("no match for block at line", i + 1)
open(os.path.basename(path), "w").write("\n".join(t))
