#!/usr/bin/env python3 -I
"""boundary.py - the line-length limit (R7) seen from the reference, version 1 and version 2: lengths around 4096, with and without a CR."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import common

print("%-18s %-10s %-10s %-10s" % ("line", "reference", "version 1", "version 2"))
for n, tail, name in [(4095, b"", "4095 bytes"), (4096, b"", "4096 bytes"), (4097, b"", "4097 bytes"), (4095, b"\r", "4095 + CR")]:
    row = []
    for cmd in (common.REF, common.IMPL_V1, common.IMPL):
        rc = common.run(cmd, [], b"a" * n + tail + b"\n")[0]
        row.append("status %d" % rc)
    print("%-18s %-10s %-10s %-10s" % ((name,) + tuple(row)))
