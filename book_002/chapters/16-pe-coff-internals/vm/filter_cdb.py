#!/usr/bin/env python3
"""filter_cdb.py < raw-cdb-output > session.txt: keep the debugger session (from the first prompt to the quit), drop carriage returns,
the DBGHELP housekeeping lines and the NatVis messages cdb prints on exit."""
import sys

lines = [l.rstrip("\r\n") for l in sys.stdin.buffer.read().decode("latin-1").split("\n")]
start = next((i for i, l in enumerate(lines) if l.startswith("0:000>")), 0)
out = []
for l in lines[start:]:
    if "natvis" in l or "MarkOperationStart" in l or l.startswith("quit:"):
        continue
    if l.startswith("0:000> q"):
        out.append(l)
        break
    if l.strip():
        out.append(l.rstrip())
sys.stdout.reconfigure(encoding="utf-8")
print("\n".join(out))
