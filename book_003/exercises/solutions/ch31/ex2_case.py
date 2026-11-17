#!/usr/bin/env python3
"""Exercise 2: the shipped suite rejects broken/zwc with ONE case (the `ws` file). Add a second, sharper case (words separated by
a tab on standard input) and show that the reference and the coreutils implementation pass it and broken/zwc fails it.
Usage: ex2_case.py"""
import os
import sys

CH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "31-project-unix-utility-suite")
sys.path.insert(0, CH)
import accept

new = accept.case("zwc", [], stdin=b"a\tb\n", files={})
for label, d in (("reference", "zig-out/bin"), ("coreutils (alt)", "alt"), ("broken", "broken")):
    r = accept.run_case(os.path.abspath(os.path.join(CH, d)), new)
    print(f"{label:16s} {'pass' if r is None else 'FAIL: ' + r.splitlines()[0]}")
shipped = [c for c in accept.fixed_cases() if c["tool"] == "zwc"]
bad = [accept.describe(c) for c in shipped if accept.run_case(os.path.abspath(os.path.join(CH, "broken")), c)]
print("cases of the shipped suite that catch broken/zwc:", bad)
