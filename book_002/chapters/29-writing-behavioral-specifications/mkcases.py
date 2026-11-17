#!/usr/bin/env python3
"""mkcases.py [--check] - build cases/curl-range.jsonl from cases/cases.in by RUNNING the real tool on each case line (the analyst's step:
the expected values are observations, then reviewed by hand). With --check, build into memory and say whether the committed file is identical."""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
out = []
for line in open(os.path.join(HERE, "cases", "cases.in")):
    if line.startswith("#") or not line.strip():
        continue
    cid, rules, kind, size, args, inc = line.rstrip("\n").split("|")
    c = {"id": cid, "rules": rules.split(","), "kind": kind, "size": int(size), "args": json.loads(args), "expect": {}}
    if inc:
        c["incidental"] = True
    out.append(c)
out.sort(key=lambda c: (c["kind"] != "http", int(c["id"][1:])))
tmp = os.path.join(HERE, "cases", ".in.jsonl")
open(tmp, "w").write("\n".join(json.dumps(c) for c in out) + "\n")
try:
    text = subprocess.run([sys.executable, "-I", os.path.join(HERE, "speccheck.py"), "--record", tmp], capture_output=True, text=True, check=True).stdout
finally:
    os.remove(tmp)
dest = os.path.join(HERE, "cases", "curl-range.jsonl")
if "--check" in sys.argv:
    same = open(dest).read() == text
    print("cases: the committed file is identical to a fresh recording" if same else "cases: DIFFERENT from a fresh recording")
    sys.exit(0 if same else 1)
open(dest, "w").write(text)
print(f"wrote {dest}: {len(out)} cases")
