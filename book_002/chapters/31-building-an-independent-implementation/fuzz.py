#!/usr/bin/env python3 -I
"""fuzz.py - crash fuzzing: mutate the inputs of the specification's cases (flip, insert and delete bytes) and look for programs that die:
a status that is not 0, 1, 2 or 3 (a signal), or a Python traceback in standard error.  Both the reference and the implementation are run.
   fuzz.py [--impl COMMAND] [--seed N] [--count N]"""
import argparse
import os
import random
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "cases"))
import common
from cases import CASES


def mutate(rng, data):
    b = bytearray(data)
    for _ in range(rng.randint(1, 4)):
        op = rng.choice(["flip", "insert", "delete", "special"])
        if op == "delete" and b:
            del b[rng.randrange(len(b))]
        elif op == "flip" and b:
            b[rng.randrange(len(b))] ^= 1 << rng.randrange(8)
        elif op == "special":
            b.insert(rng.randint(0, len(b)), rng.choice([0, 9, 10, 13, 0x80, 0xFF, 0xC3, 0x2D]))
        else:
            b.insert(rng.randint(0, len(b)), rng.randrange(256))
    return bytes(b)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--impl", default="impl/tabfmt.py")
    ap.add_argument("--seed", type=int, default=7)
    ap.add_argument("--count", type=int, default=400)
    a = ap.parse_args()
    impl = [sys.executable, "-I", os.path.join(HERE, a.impl)] if a.impl.endswith(".py") else common.command(a.impl)
    rng = random.Random(a.seed)
    d = common.workdir()
    seeds = [c for c in CASES if c[3]]
    crashes = {"ref": [], "impl": []}
    for _ in range(a.count):
        cid, _, argv, stdin = rng.choice(seeds)
        data = mutate(rng, stdin)
        for who, cmd in (("ref", common.REF), ("impl", impl)):
            rc, so, se = common.run(cmd, argv, data, cwd=d)
            if rc not in (0, 1, 2, 3) or b"Traceback" in se:
                crashes[who].append((cid, argv, data, rc, se.decode("latin-1").strip().splitlines()[-1:] if se else []))
    shutil.rmtree(d)
    print("fuzz: seed=%d inputs=%d" % (a.seed, a.count))
    for who in ("ref", "impl"):
        print("%-4s crashes: %d" % (who, len(crashes[who])))
    kinds = {}
    for cid, argv, data, rc, last in crashes["impl"]:
        kind = (last[0].split(":")[0] if last else "status %d" % rc)
        kinds.setdefault(kind, []).append((cid, argv, data))
    for kind in sorted(kinds):
        cid, argv, data = kinds[kind][0]
        print("  %2d x %-22s first: seeded from %s, argv=%r, input=%r" % (len(kinds[kind]), kind, cid, argv, data[:30]))
    return 1 if crashes["impl"] or crashes["ref"] else 0


if __name__ == "__main__":
    sys.exit(main())
