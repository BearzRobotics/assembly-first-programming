#!/usr/bin/env python3
"""whichfunc.py UNSTRIPPED-BINARY ADDRESS... - which function (from `nm`) contains each address? The answer key for a stripped copy of the same program."""
import bisect
import re
import subprocess
import sys

rows = []
for line in subprocess.run(["nm", "-n", "--defined-only", sys.argv[1]], capture_output=True, text=True).stdout.splitlines():
    m = re.match(r"([0-9a-f]+) [Tt] (\S+)", line)
    if m:
        rows.append((int(m.group(1), 16), m.group(2)))
starts = [r[0] for r in rows]
for arg in sys.argv[2:]:
    a = int(arg, 16)
    i = bisect.bisect_right(starts, a) - 1
    print(f"{arg}: {rows[i][1]}" if i >= 0 else f"{arg}: before the first function")
