#!/usr/bin/env python3
"""challenge_accept.py: the acceptance tests for the fifth utility, zuniq, built on the chapter's accept.py and model.py.
    python3 challenge_accept.py [--bin DIR] [--random N]      (default DIR: ./zig-out/bin)"""
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "31-project-unix-utility-suite")
sys.path.insert(0, CH)
sys.path.insert(0, HERE)
import accept
import uniq_model  # noqa: F401  (registers zuniq in model.TOOLS)

DUPS = b"a\na\nb\nB\nb\n\n\nc\nc\nc\nd\n"
FILES = {"d.txt": DUPS, "nonl": b"x\nx\ny", "empty": b"", "one": b"only\n", "case": b"Foo\nfoo\nFOO\nbar\n"}


def cases():
    c = []
    for a in [["d.txt"], ["-c", "d.txt"], ["-d", "d.txt"], ["-cd", "d.txt"], ["-i", "d.txt"], ["-ci", "case"], ["-di", "case"],
              ["nonl"], ["-c", "nonl"], ["empty"], ["-c", "empty"], ["one"], ["-"], ["-c"], [], ["nofile"], ["-x"], ["--count", "one"],
              ["--repeated", "--ignore-case", "case"], ["--", "d.txt"]]:
        c.append(accept.case("zuniq", a, stdin=b"s\ns\nt\n", files=FILES, check_stderr=("first" if a == ["-x"] else (a != ["d.txt", "one"]))))
    c.append(accept.case("zuniq", ["--help"], files=FILES, prefix=True))
    return c


def random_cases(n):
    rnd = random.Random(7)
    pieces = [b"a\n", b"a\n", b"A\n", b"b\n", b"\n", b"x y\n", b"b"]
    out = []
    for _ in range(n):
        data = b"".join(rnd.choice(pieces) for _ in range(rnd.randint(0, 25)))
        args = [o for o in ("-c", "-d", "-i") if rnd.random() < 0.4]
        out.append(accept.case("zuniq", args + rnd.choice([[], ["f"], ["-"]]), stdin=data, files={"f": data}))
    return out


if __name__ == "__main__":
    binary = os.path.join(HERE, "zig-out", "bin")
    n = 0
    if "--bin" in sys.argv:
        binary = os.path.abspath(sys.argv[sys.argv.index("--bin") + 1])
    if "--random" in sys.argv:
        n = int(sys.argv[sys.argv.index("--random") + 1])
    cs = random_cases(n) if n else cases()
    bad = 0
    for i, c in enumerate(cs, 1):
        r = accept.run_case(binary, c)
        if r:
            bad += 1
            print(f"FAIL {i:3d}  {accept.describe(c)}\n      {r}")
    print(f"{len(cs) - bad} of {len(cs)} cases pass")
    sys.exit(1 if bad else 0)
