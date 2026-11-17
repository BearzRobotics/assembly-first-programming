#!/usr/bin/env python3 -I
"""check_chapter.py - the chapter's own checks (about a minute): the claims the text makes about the harness, the implementations and the record."""
import hashlib
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "cases"))
from cases import CASES

failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:400])


def run(*args, cwd=HERE):
    p = subprocess.run([sys.executable, "-I"] + list(args), cwd=cwd, capture_output=True, text=True, timeout=900)
    return p.returncode, p.stdout + p.stderr


# -- the specification: every rule has a test case (R3 is exercised by every status check, not by a case of its own)
spec = open(os.path.join(HERE, "spec", "tabfmt-spec.md")).read()
rules = sorted(set(re.findall(r"\*\*(R\d+)\*\*", spec)), key=lambda r: int(r[1:]))
tagged = {c[1] for c in CASES}
check(len(rules) == 17, "the specification has 17 rules", rules)
check([r for r in rules if r not in tagged] == ["R3"], "every rule except R3 has at least one case", [r for r in rules if r not in tagged])
v1 = open(os.path.join(HERE, "spec", "tabfmt-spec-v1.md")).read()
check(len(set(re.findall(r"\*\*(V1-\d+)\*\*", v1))) == 9, "specification version 1 has 9 rules")

# -- conformance
rc, out = run("conform.py", "ref")
check(rc == 0 and out.strip().endswith("55 cases, 0 failed"), "the reference passes its own cases (the cases are observations)", out[-200:])
rc, out = run("conform.py")
check(rc == 0 and out.strip().endswith("55 cases, 0 failed"), "version 2 passes the 55 cases (D1 cases expect the documented deviation)", out[-300:])
rc, out = run("conform.py", "impl/tabfmt_v1.py")
check(rc == 1 and out.strip().endswith("55 cases, 20 failed"), "version 1 fails 20 of the 55 cases", out[-300:])
failing = {l.split()[1] for l in out.splitlines() if l.startswith("FAIL")}
check({"crlf", "nul-mid", "limit-4096", "utf8-width", "right-empty", "directory", "opt-bundle", "two-files"} <= failing, "the failures include the CR, NUL, limit, width, empty-cell, directory and option cases")

# -- differential testing
rc, out = run("difftest.py", "--seed", "1", "--count", "500")
check(rc == 0 and "unexplained differences: 0" in out and "known deviation D1" in out, "version 2: 0 unexplained differences, D1 reported as known (500 cases)", out[-400:])
rc, out = run("difftest.py", "--seed", "1", "--count", "500", "--impl", "impl/tabfmt_v1.py")
rows = {l.split()[0]: l.split() for l in out.splitlines() if re.match(r"^\w+\s+\d+\s+\d+\s", l)}
check(rc == 1 and all(int(rows[t][2]) > 0 for t in ("optstyle", "cr", "nul", "utf8", "badutf8", "limit", "emptycell", "filearg", "usage")), "version 1: every special feature produces differences (500 cases)", out[-600:])
check(rows["hdrblank"][2] in ("0", "1", "2", "3", "4", "5", "6", "7", "8", "9"), "version 1: the blank-header feature rarely differs (it is a consequence of the empty-cell rule)", rows["hdrblank"])
rc, out = run("difftest.py", "--seed", "2", "--count", "400", "--impl", "impl/tabfmt_v1.py", "--no-known")
check(rc == 1, "with --no-known the deviation is also reported as a failure for a version that crashes on -w abc")

# -- fuzzing
rc, out = run("fuzz.py", "--count", "400")
check(rc == 0 and "ref  crashes: 0" in out and "impl crashes: 0" in out, "version 2 and the reference survive 400 mutated inputs", out)
rc, out = run("fuzz.py", "--count", "400", "--impl", "impl/tabfmt_v1.py")
check(rc == 1 and "UnicodeDecodeError" in out and "ValueError" in out and "ref  crashes: 0" in out, "version 1 crashes with UnicodeDecodeError and ValueError; the reference does not", out)

# -- the harness against faults
rc, out = run("mutants.py")
check("8 caught" in out or (out.count("caught by case") == 8 and "9 mutants, 1 survived" in out and "equivalent: split once or all" in out and "SURVIVED" in out), "the generator catches the 8 real faults; only the equivalent mutant survives", out)
rc, out = run("mutants.py", "--conform", "--harder")
check("3 mutants, 3 survived the cases" in out, "the 55 cases miss the 3 harder mutants", out)
rc, out = run("mutants.py", "--conform", "--harder", "--extra", "../../exercises/solutions/ch30/ex1-cases.py")
check("3 mutants, 0 survived the cases" in out, "the three cases of exercise 1 kill them", out)

# -- ddmin
big = os.path.join(HERE, "out", "big.in")
p = subprocess.run([sys.executable, "-I", "ddmin.py"], stdin=open(big, "rb"), cwd=HERE, capture_output=True, text=True, timeout=600)
check("reduced input: b'\\x00'" in p.stdout, "ddmin reduces the 300-line table to one NUL byte", p.stdout)

# -- the implementation record is current
rec = open(os.path.join(HERE, "records", "tabfmt-v2.md")).read()
stale = []
for rel in ["spec/tabfmt-spec.md", "impl/tabfmt.py", "cases/cases.py", "cases/expected.json", "deviations.json"]:
    h = hashlib.sha256(open(os.path.join(HERE, rel), "rb").read()).hexdigest()
    if "`%s`  sha256 `%s`" % (rel, h) not in rec:
        stale.append(rel)
check(not stale, "records/tabfmt-v2.md names the current hashes (run `make record` after a change)", stale)

# -- Chapter 23's differential test, used in section 30.10
p = subprocess.run([sys.executable, "-I", os.path.join(HERE, "..", "23-reverse-engineering-binary-file-formats", "fuzz_zpk.py")], capture_output=True, text=True, timeout=300)
check(p.returncode == 0 and "FAIL" not in p.stdout and p.stdout.count("pass") == 4, "Chapter 23's fuzz_zpk.py passes (4 checks)", p.stdout + p.stderr)

print("FAILED: %d" % failed if failed else "pass")
sys.exit(1 if failed else 0)
