#!/usr/bin/env python3
"""mapoffset.py SYMBOLFILE OFFSET... - name the function that contains each offset: a stack trace from the STRIPPED program
(strace -k prints "curl(+0x602f5)") looked up in the symbol table of the build that has names (`nm -n`). Both builds have the same
code at the same addresses (see the case study), so an offset means the same thing in either."""
import bisect
import subprocess
import sys

syms = []
for line in subprocess.run(["nm", "-n", "--defined-only", sys.argv[1]], capture_output=True, text=True, check=True).stdout.splitlines():
    p = line.split()
    if len(p) == 3 and p[1] in "tTwW":
        syms.append((int(p[0], 16), p[2]))
addrs = [a for a, _ in syms]
for off in sys.argv[2:]:
    o = int(off, 16)
    i = bisect.bisect_right(addrs, o) - 1
    print(f"{off} {syms[i][1]}+0x{o - syms[i][0]:x}" if i >= 0 else f"{off} ?")
