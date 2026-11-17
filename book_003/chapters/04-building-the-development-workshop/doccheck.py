#!/usr/bin/env python3
"""doccheck.py FILE.zig... - every `pub` declaration must be preceded by a doc comment (///), and the file must start with a
module comment (//!). Prints the declarations that are not, and exits 1 if there are any. A small stand-in for the review habit of
Chapter 4 section 4.8: documentation that is checked does not rot as quickly."""
import re, sys
bad = 0
for path in sys.argv[1:]:
    lines = open(path).read().split("\n")
    if not (lines and lines[0].startswith("//!")):
        print(f"{path}:1: no module comment (//!) at the top"); bad += 1
    for i, l in enumerate(lines):
        if re.match(r"pub\s+(fn|const|var|inline fn|extern fn|export fn)\b", l):
            j = i - 1
            while j >= 0 and lines[j].lstrip().startswith("///"): j -= 1
            if j == i - 1:
                print(f"{path}:{i + 1}: public declaration without a /// comment: {l.strip()[:60]}"); bad += 1
sys.exit(1 if bad else 0)
