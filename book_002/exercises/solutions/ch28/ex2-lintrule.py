#!/usr/bin/env python3
"""ex2-lintrule.py FILE - the extra lint rule of exercise 2: memory-layout language (an offset into a structure, or [reg+0x..]).
Prints one line per hit; exit status 1 if any."""
import re
import sys

RULES = [re.compile(r'\boffset\s+0x[0-9a-fA-F]+'), re.compile(r'\[\w+\+0x[0-9a-fA-F]+\]')]
text = open(sys.argv[1], encoding="utf-8").read()
hits = [m.group(0) for rx in RULES for m in rx.finditer(text)]
for h in hits:
    print("memory layout:", h)
sys.exit(1 if hits else 0)
