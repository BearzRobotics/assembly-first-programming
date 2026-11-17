#!/usr/bin/env python3
"""grade.py "COMMAND" [--challenge] - run your parser on the project's files and compare its output with the expected output.

  python3 grade.py "python3 myparser.py"

COMMAND is run as  COMMAND FILE  for each file. For a good file it must print the canonical CSV (see the chapter: t_us,channel,kind,value, one
line per record, two decimals) and exit with status 0; the grader compares the SHA-256 of what it printed with the expected one (the expected
text is not stored here: only its hash). For a damaged file it must print nothing on standard output, say something on standard error, exit with a
non-zero status and not crash with a traceback. The held-out files are in out/holdout: your parser has not seen their expected output either.
"""
import hashlib
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
DAMAGED = ["samples/corrupt_v2.sgl", "samples/truncated_v1.sgl"]


def expected():
    table = {}
    for line in open(os.path.join(HERE, "expected.sha256")):
        h, name = line.split()
        table[name] = h
    return table


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        sys.exit(__doc__)
    cmd = args[0]
    want = expected()
    names = [n for n in sorted(want) if n.startswith("challenge/") == ("--challenge" in sys.argv)]
    names += [] if "--challenge" in sys.argv else DAMAGED
    passed = 0
    for name in names:
        p = subprocess.run(f"{cmd} {os.path.join(OUT, name)}", shell=True, capture_output=True, text=True, timeout=60)
        if name in DAMAGED:
            ok = p.returncode != 0 and p.stdout == "" and p.stderr.strip() != "" and "Traceback" not in p.stderr
            why = f"exit {p.returncode}, {len(p.stdout)} bytes on stdout, stderr {p.stderr.strip()[:50]!r}"
        else:
            ok = p.returncode == 0 and hashlib.sha256(p.stdout.encode()).hexdigest() == want[name]
            why = f"exit {p.returncode}, {len(p.stdout.splitlines())} lines" + ("" if ok else "; first line: " + (p.stdout.splitlines() or ["(none)"])[0][:60])
        print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "   (" + why + ")"))
        passed += ok
    print(f"{passed} of {len(names)} files")
    return 0 if passed == len(names) else 1


if __name__ == "__main__":
    sys.exit(main())
