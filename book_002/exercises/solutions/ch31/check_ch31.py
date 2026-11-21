#!/usr/bin/env python3 -I
"""check_ch31.py - re-derives the solutions of Chapter 31 from the programs (about two minutes).  Needs `make` in the chapter first."""
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "31-building-an-independent-implementation"))
sys.path.insert(0, CH)
import common
import ddmin

failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:400])


def py(*args, stdin=None):
    p = subprocess.run([sys.executable, "-I"] + list(args), cwd=CH, input=stdin, capture_output=True, timeout=900)
    return p.returncode, p.stdout.decode("latin-1") + p.stderr.decode("latin-1")


work = common.workdir()
V1, V2, REF = common.IMPL_V1, common.IMPL, common.REF

# ---- ex1
extra = os.path.join(HERE, "ex1-cases.py")
rc, out = py("conform.py", "--extra", extra)
check(rc == 0 and out.strip().endswith("58 cases, 0 failed"), "ex1: the three extra cases pass for version 2 (58 cases)", out[-200:])
rc, out = py("mutants.py", "--conform", "--harder", "--extra", extra)
check("3 mutants, 0 survived the cases" in out, "ex1: and they kill the three harder mutants", out)
rc, out = py("mutants.py", "--conform", "--harder")
check("3 mutants, 3 survived the cases" in out, "ex1: without them all three survive", out)

# ---- ex2
def mini(argv, data):
    return ddmin.minimize(V1, argv, data, work)

check(mini([], b"abc\tx\r\nd\te\r\nfgh\ti\n") == b"\r", "ex2: a carriage return reduces to one CR byte")
check(mini([], b"ab\0cd\tx\nlonger\ty\n") == b"\0", "ex2: a NUL byte reduces to one NUL byte")
check(mini(["-r"], b"1\tx\n\ty\n22\tz\n") == b"1\n\t\n22", "ex2: the empty-cell case reduces to three lines (1, an empty cell, 22)")
small = mini([], "café\t1\nab\t22\n".encode())
check(small == b"\xa9", "ex2: the minimiser slides from the width difference to the decode crash (the single byte A9)", small)
for n, want in [(4095, 0), (4096, 3), (4097, 3)]:
    data = b"a" * n + b"\n"
    check(common.run(REF, [], data)[0] == want and common.run(V2, [], data)[0] == want, "ex2: a %d-byte line gives status %d (original and version 2)" % (n, want))
check(common.run(V1, [], b"a" * 4096 + b"\n")[0] == 0, "ex2: version 1 accepts the 4096-byte line")
check(common.run(REF, ["dir"], cwd=work)[:2] == (0, b"") and common.run(V1, ["dir"], cwd=work)[0] == 1, "ex2: a directory: original status 0 and no output; version 1 status 1")
check(common.run(REF, ["-rH"], b"a\n1\n")[0] == 0 and common.run(V1, ["-rH"], b"a\n1\n")[0] == 2, "ex2: -rH: original status 0; version 1 status 2")
check(common.run(REF, ["a.tsv", "a.tsv"], cwd=work)[2] == b"tabfmt: too many arguments\n" and common.run(V1, ["a.tsv", "a.tsv"], cwd=work)[0] == 0, "ex2: two files: the original refuses, version 1 takes the last")
e = "é\tx\nab\ty\n".encode()
check(common.run(REF, [], e)[1] != common.run(V1, [], e)[1] and common.run(V2, [], e)[1] == common.run(REF, [], e)[1], "ex2: é: version 1 pads by characters, the original and version 2 by bytes")

# ---- ex3
big = open(os.path.join(CH, "out", "big.in"), "rb").read()
check(len(big) > 5000 and mini([], big) == b"\0", "ex3: the 300-line table (%d bytes) reduces to one NUL byte" % len(big))

# ---- ex4
want = {"2147483647": (0, b"abcdefgh  x\n"), "2147483648": (2, b""), "4294967296": (0, b"abcdefgh  x\n"),
        "4294967297": (0, b"~  x\n"), "99999999999": (0, b"abcdefgh  x\n")}
got = {w: common.run(REF, ["-w", w], b"abcdefgh\tx\n")[:2] for w in want}
check(got == want, "ex4: the original's answers for the five widths are those of the table", got)
src = open(os.path.join(CH, "impl", "tabfmt.py")).read()
patched = src.replace("    n = int(text)\n", "    n = int(text)\n    if n > 2147483647:\n        die(\"bad width\", 2)\n")
check(patched != src, "ex4: the one-line change applies to parse_width")
tmp = tempfile.mkdtemp(prefix="ch30-")
open(os.path.join(tmp, "p.py"), "w").write(patched)
P = [sys.executable, "-I", os.path.join(tmp, "p.py")]
r = [common.run(P, ["-w", w], b"abcdefgh\tx\n")[:2] for w in want]
check([x[0] for x in r] == [0, 2, 2, 2, 2], "ex4: with the change every width above 2147483647 is a usage error")
shutil.rmtree(tmp)

# ---- ex5
check(common.run(V1, [], b"\xff")[0] == 1 and b"UnicodeDecodeError" in common.run(V1, [], b"\xff")[2] and common.run(REF, [], b"\xff")[:2] == (0, b"\xff\n"), "ex5: the single byte FF crashes version 1, not the original")
r1 = common.run(V1, ["-w", "abc"], b"")
check(r1[0] == 1 and b"ValueError" in r1[2] and common.run(REF, ["-w", "abc"], b"")[0] == 0, "ex5: -w abc crashes version 1, not the original")
check(common.run(V2, [], b"\xff")[:2] == (0, b"\xff\n") and common.run(V2, ["-w", "abc"], b"")[0] == 2, "ex5: version 2 passes the first and refuses the second (D1)")

# ---- ex6
rec = open(os.path.join(HERE, "ex6-record.md")).read()
for rel in ("spec/tabfmt-spec-v1.md", "impl/tabfmt_v1.py"):
    h = hashlib.sha256(open(os.path.join(CH, rel), "rb").read()).hexdigest()
    check("`%s`  sha256 `%s`" % (rel, h) in rec, "ex6: the record names the current hash of " + rel)
check(all(("## %d." % i) in rec for i in range(1, 6)), "ex6: the record has its five sections")
rc, out = py("conform.py", "impl/tabfmt_v1.py")
check("55 cases, 20 failed" in rec and out.strip().endswith("55 cases, 20 failed"), "ex6: '55 cases, 20 failed' is true")
rc, out = py("difftest.py", "--seed", "1", "--count", "500", "--impl", "impl/tabfmt_v1.py")
check("unexplained differences: 176" in rec and "unexplained differences: 176" in out, "ex6: 176 unexplained differences is true")
rc, out = py("fuzz.py", "--impl", "impl/tabfmt_v1.py")
check("impl crashes: 171 (154 UnicodeDecodeError, 17 ValueError)" in rec and "154 x UnicodeDecodeError" in out and "17 x ValueError" in out and "impl crashes: 171" in out, "ex6: 171 crashes (154 and 17) is true")

# ---- challenge
exe = os.path.join(tempfile.mkdtemp(prefix="ch30c-"), "tabfmt_c")
cc = subprocess.run(["gcc", "-O1", "-Wall", "-Wextra", "-o", exe, os.path.join(HERE, "challenge-tabfmt.c")], capture_output=True, text=True)
check(cc.returncode == 0 and cc.stderr == "", "challenge: challenge-tabfmt.c compiles without warnings", cc.stderr)
rc, out = py("conform.py", exe)
check(rc == 0 and out.strip().endswith("55 cases, 0 failed"), "challenge: it passes the 55 cases", out[-300:])
rc, out = py("difftest.py", "--seed", "9", "--count", "800", "--impl", exe)
check(rc == 0 and "unexplained differences: 0" in out, "challenge: 800 differential cases (seed 9): 0 unexplained", out[-300:])
shutil.rmtree(os.path.dirname(exe))

# ---- documentation exercise
if shutil.which("column"):
    ver = subprocess.run(["column", "--version"], capture_output=True, text=True).stdout.strip()
    print("      (column: %s)" % ver)
    T = "\t"
    def col(data, *args):
        return subprocess.run(["column", "-t", "-s", T] + list(args), input=data, capture_output=True, timeout=30).stdout
    tab = b"a\tb\n\nccc\td\n"
    check(col(tab) == b"a    b\nccc  d\n", "doc: column drops the empty line")
    check(col(tab, "-L") == b"a    b\n     \nccc  d\n", "doc: with -L the empty line is kept but padded with spaces")
    check(col(b"a\xff\tb\nccc\td\n") == b"a\\xff  b\nccc    d\n", "doc: an invalid byte is written as the four characters \\xff")
    check(col(b"a\tb\nccc\td\n", "-o", "|") == b"a  |b\nccc|d\n", "doc: -o sets the column separator (default two spaces)")
    check(col(b"x\ty\n12\t3\n", "-R", "1") == b" x  y\n12  3\n", "doc: -R 1 right-aligns column 1, header included")
    check(col(b"longer\tb\n") == b"longer  b\n" and col(b"a\t\tc\nlonger\tb\t\n").endswith(b"  \n"), "doc: column keeps the trailing padding")
    t = common.run(REF, [], tab)[1]
    check(t == b"a    b\n\nccc  d\n", "doc: tabfmt keeps the empty line and prints no padding on it", t)
else:
    print("skip  doc: column is not installed")

shutil.rmtree(work)
print("FAILED: %d" % failed if failed else "pass")
sys.exit(1 if failed else 0)
