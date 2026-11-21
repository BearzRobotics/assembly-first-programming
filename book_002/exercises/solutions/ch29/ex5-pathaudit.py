#!/usr/bin/env python3
"""ex5-pathaudit.py LOG - a stricter audit than provlog.py audit: decide by the PATH, not by the kind a person typed.
Rule: no `implementer` record may name a path under analysis/ (read, wrote or anything else). Exit status 1 on a violation."""
import json
import sys

bad = 0
for line in open(sys.argv[1]):
    if not line.strip():
        continue
    r = json.loads(line)
    if r["role"] == "implementer" and r["path"].replace("\\", "/").lstrip("./").startswith("analysis/"):
        print(f"VIOLATION record {r['n']}: the implementer touched {r['path']} (labelled kind {r['kind']})")
        bad += 1
print("pathaudit: clean" if not bad else f"pathaudit: {bad} violation(s)")
sys.exit(1 if bad else 0)
