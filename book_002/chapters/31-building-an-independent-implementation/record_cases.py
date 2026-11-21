#!/usr/bin/env python3 -I
"""record_cases.py - run every case of cases/cases.py through the reference and write cases/expected.json (the observations)."""
import json
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "cases"))
import common
from cases import CASES

d = common.workdir()
out = {}
for cid, rule, argv, stdin in CASES:
    rc, so, se = common.run(common.REF, argv, stdin, cwd=d)
    out[cid] = {"rule": rule, "rc": rc, "out": so.decode("latin-1"), "err": se.decode("latin-1")}
shutil.rmtree(d)
with open(os.path.join(common.HERE, "cases", "expected.json"), "w") as f:
    json.dump(out, f, indent=1, sort_keys=True)
    f.write("\n")
print("recorded %d cases" % len(out))
