#!/usr/bin/env python3
"""tidy.py - read a Zig panic or a debugger transcript on standard input and print it without what changes from run to run: thread
ids, addresses, absolute paths, and the three-line source excerpts Zig prints under each frame.
    ./zig-out/bin/fault index 2>&1 | python3 -I tidy.py
A frame `/abs/src/fault.zig:9:17: 0x12050a7 in at (fault.zig)` becomes `fault.zig:9:17 in at`; `thread 123 panic: msg` becomes `panic: msg`;
a fault address other than 0 becomes ADDR. Lines it does not recognise are kept (with 0x... numbers and process ids replaced)."""
import re
import sys

FRAME = re.compile(r"^\S*?([\w.]+\.zig):(\d+):(\d+): 0x[0-9a-f]+ in (\S+) \(.*\)$")
lines = sys.stdin.read().split("\n")
if lines and lines[-1] == "":
    lines.pop()
out, i = [], 0
while i < len(lines):
    line = lines[i]
    m = FRAME.match(line)
    if m:
        out.append(f"{m.group(1)}:{m.group(2)}:{m.group(3)} in {m.group(4)}")
        if i + 2 < len(lines) and re.match(r"^\s*\^", lines[i + 2]):       # the source line and the caret under it
            i += 3
        else:
            i += 1
        continue
    line = re.sub(r"^thread \d+ panic:", "panic:", line)
    line = re.sub(r"(address )0x(?!0\b)[0-9a-f]+", r"\1ADDR", line)
    line = re.sub(r"0x[0-9a-f]{5,}", "0xADDR", line)
    line = re.sub(r"==\d+==", "==PID==", line)
    out.append(line)
    i += 1
print("\n".join(out))
