#!/usr/bin/env python3
"""namefuncs.py MAPFILE - read Ghidra output on standard input and replace FUN_00401234 / thunk_FUN_00401234 by the names in MAPFILE ('address name' per line)."""
import re, sys
names = {int(a, 16): n for a, n in (l.split() for l in open(sys.argv[1]))}
print(re.sub(r"(?:thunk_)?FUN_([0-9a-f]{8})", lambda m: names.get(int(m.group(1), 16), m.group(0)), sys.stdin.read()), end="")
