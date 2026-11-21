#!/usr/bin/env python3
"""edges.py - what the tool writes for `file://` ranges around the edges of a 20-byte file (bytes 0123456789abcdefghij).
One line per argument: the output (in quotes) and the exit status. Used by Chapter 30 to show where the boundaries are."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import speccheck  # noqa: E402

curl = [os.path.realpath(speccheck.DEFAULT_CURL)]
groups = [
    ("A-B", ["0-0", "0-19", "0-20", "19-19", "19-25", "20-20", "21-30"]),
    ("A-", ["19-", "20-", "21-"]),
    ("-S", ["-1", "-20", "-21", "-22"]),
    ("bad", ["5-3", "-0", "abc", "+3-5"]),
]
for title, args in groups:
    print(f"{title}:")
    for a in args:
        r = speccheck.observe_file(curl, ["-r", a], 20)
        print(f"  -r {a:<6} {r['stdout']!r:<24} status {r['status']}")
