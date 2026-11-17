#!/usr/bin/env python3 -I
"""conform.py [COMMAND] - run the specification's cases through COMMAND (default: impl/tabfmt.py) and compare with cases/expected.json.
   Prints one line per failing case and a summary; exit status 1 if any case fails.  'ref' means the reference binary (a sanity check)."""
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "cases"))
import common
from cases import CASES


def load_extra(path, d):
    """--extra FILE: a Python file defining CASES (same tuples as cases/cases.py); its expected results are observed from the reference now."""
    ns = {}
    exec(compile(open(path).read(), path, "exec"), ns)
    cases, exp = ns["CASES"], {}
    for cid, rule, args, stdin in cases:
        rc, so, se = common.run(common.REF, args, stdin, cwd=d)
        exp[cid] = {"rule": rule, "rc": rc, "out": so.decode("latin-1"), "err": se.decode("latin-1")}
    return cases, exp


def main(argv):
    extra = None
    if "--extra" in argv:
        k = argv.index("--extra")
        extra = argv[k + 1]
        argv = argv[:k] + argv[k + 2:]
    which = argv[0] if argv else "impl/tabfmt.py"
    cmd = common.REF if which == "ref" else ([common.sys.executable, "-I", os.path.join(HERE, which)] if which.endswith(".py") else which)
    expected = json.load(open(os.path.join(HERE, "cases", "expected.json")))
    if which != "ref" and "v1" not in which:          # the documented deviations (deviations.json) replace the recorded observation
        for dev in json.load(open(os.path.join(HERE, "deviations.json"))).values():
            for cid in dev["cases"]:
                expected[cid] = dict(expected[cid], **dev["expect"])
    d = common.workdir()
    bad = 0
    cases = list(CASES)
    if extra:
        more, exp = load_extra(extra, d)
        cases += more
        expected.update(exp)
    for cid, rule, args, stdin in cases:
        rc, so, se = common.run(cmd, args, stdin, cwd=d)
        e = expected[cid]
        got = {"rc": rc, "out": so.decode("latin-1"), "err": se.decode("latin-1")}
        diff = [k for k in ("rc", "out", "err") if got[k] != e[k]]
        if diff:
            bad += 1
            print("FAIL %-18s %s  differs in: %s" % (cid, rule, ", ".join(diff)))
    shutil.rmtree(d)
    print("%d cases, %d failed" % (len(cases), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
