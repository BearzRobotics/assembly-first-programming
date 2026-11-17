#!/usr/bin/env python3
"""ex7_solve.py - the answer to Chapter 26, exercise 7: print vm1's equations and solve them. Uses the chapter's vmtools.py and vmsolve.py."""
import os, sys
CH = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "26-difficult-samples"))
sys.path.insert(0, CH)
import vmtools, vmsolve
path = os.path.join(CH, "out", "vm1")
ops = [l.split() for l in vmtools.dis(path, "0=loadin,1=xori,2=addi,3=eq,4=end")]
for i in range(8):
    g = ops[4 * i: 4 * i + 4]
    a, b, t = int(g[1][2]), int(g[2][2]), int(g[3][2])
    print(f"position {i}: ((key[{i}] ^ {a}) + {b}) mod 256 == {t}")
print(vmsolve.solve(path, "0=loadin,1=xori,2=addi,3=eq,4=end"))
