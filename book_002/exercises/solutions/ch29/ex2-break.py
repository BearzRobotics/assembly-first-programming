#!/usr/bin/env python3
"""ex2-break.py - break rule R14 in the model on purpose (a suffix of size plus one becomes an error) and show that the cases and the random test notice.
Prints the failing case ids and the index of the first random line that disagrees."""
import os
import sys

CH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "29-writing-behavioral-specifications")
sys.path.insert(0, CH)
import range_model  # noqa: E402
import speccheck  # noqa: E402

good_predict_file = range_model.predict_file


def broken(args, size):
    ranges, _ = range_model.parse_cli(args) if "" not in args[1::2] else ([], [])
    r = good_predict_file(args, size)
    if r is not None and ranges:
        parsed = range_model.parse_file_range(range_model.header_value(ranges[-1]))
        if parsed and parsed[0] == "suffix" and parsed[1] == size + 1:
            return {"stdout": b"", "status": 36, "stderr": [range_model.MSG36_SUFFIX]}
    return r


range_model.predict_file = broken
cases = speccheck.load(os.path.join(CH, "cases", "curl-range.jsonl"))
failing = []
for c in cases:
    want = speccheck.model_observed(c)
    if any(want.get(k) != v for k, v in c["expect"].items()):
        failing.append(c["id"])
print("cases that fail against the broken model:", " ".join(failing))
import random  # noqa: E402
rng = random.Random(1)
rec = speccheck.Recorder()
curl = [os.path.realpath(speccheck.DEFAULT_CURL)]
for i in range(1, 2001):
    c = speccheck.random_args(rng)
    want = speccheck.model_observed(c)
    if want is None or (c["kind"] == "file" and speccheck.re.search(r"\d{19,}", " ".join(c["args"]))):
        continue
    got = speccheck.observe(curl, c, rec)
    keys = ("range_headers", "status", "stderr") if c["kind"] == "http" else ("stdout", "status", "stderr")
    if {k: got[k] for k in keys} != {k: want[k] for k in keys}:
        print(f"first random mismatch at line {i}: {c['kind']} size={c['size']} args={c['args']}")
        break
else:
    print("no random mismatch in 2000 lines")
