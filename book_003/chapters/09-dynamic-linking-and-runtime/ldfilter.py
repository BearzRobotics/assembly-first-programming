#!/usr/bin/env python3
"""ldfilter.py WORD... - read LD_DEBUG output on standard input, drop the process id prefix, show the chapter directory as '.',
and keep only the lines that contain one of the words (all lines if no word is given)."""
import os
import re
import sys

here = os.getcwd()
words = sys.argv[1:]
for line in sys.stdin:
    line = re.sub(r"^\s*\d+:\s?", "", line.rstrip("\n")).replace(here, ".")
    if not words or any(w in line for w in words):
        print(line)
