#!/usr/bin/env python3 -I
"""ddmin.py - reduce a failing input to a small one.  A case 'fails' when the implementation and the reference disagree.
   ddmin.py --argv '-r -H' [--impl COMMAND] < big.in      prints the reduced input (repr) and the two results.
The reduction removes chunks of lines, then single lines, then single bytes, as long as the two programs still disagree
(Zeller's delta debugging, simplified: it keeps the input a list of pieces and tries to delete them)."""
import argparse
import os
import shlex
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import common


def reduce(pieces, fails):
    """Delete pieces (a list) while fails(pieces) stays true; returns a locally minimal list."""
    n = 2
    while len(pieces) >= 2:
        size = max(1, len(pieces) // n)
        reduced = False
        for start in range(0, len(pieces), size):
            cand = pieces[:start] + pieces[start + size:]
            if cand and fails(cand):
                pieces, n, reduced = cand, max(n - 1, 2), True
                break
        if not reduced:
            if size == 1:
                break
            n = min(len(pieces), n * 2)
    if len(pieces) == 1 and fails([]):
        pieces = []
    return pieces


def minimize(impl, argv, data, cwd):
    def differs(blob):
        return common.run(common.REF, argv, blob, cwd=cwd) != common.run(impl, argv, blob, cwd=cwd)
    if not differs(data):
        return None
    lines = data.split(b"\n")
    lines = reduce(lines, lambda ls: differs(b"\n".join(ls)))
    blob = b"\n".join(lines)
    chars = [bytes([b]) for b in blob]
    chars = reduce(chars, lambda cs: differs(b"".join(cs)))
    return b"".join(chars)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--argv", default="")
    ap.add_argument("--impl", default="impl/tabfmt_v1.py")
    a = ap.parse_args()
    impl = [sys.executable, "-I", os.path.join(HERE, a.impl)] if a.impl.endswith(".py") else common.command(a.impl)
    argv = shlex.split(a.argv)
    d = common.workdir()
    small = minimize(impl, argv, sys.stdin.buffer.read(), d)
    if small is None:
        print("the two programs agree on this input")
        return 1
    print("reduced input: %r" % small)
    print("ref : %r" % (common.run(common.REF, argv, small, cwd=d),))
    print("impl: %r" % (common.run(impl, argv, small, cwd=d)[:2],))
    shutil.rmtree(d)
    return 0


if __name__ == "__main__":
    sys.exit(main())
