#!/usr/bin/env python3
"""check_ch27.py - re-derive the Chapter 27 exercise answers (run `make` in the chapter directory first; it is run by `make test`)."""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "27-clean-room-principles")
CH23 = os.path.join(CH, "..", "23-reverse-engineering-binary-file-formats")
os.chdir(CH)
failed = 0


def sh(cmd, cwd=None):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=cwd or CH, timeout=600)


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:500])


subprocess.run(["make", "-s"], cwd=CH, check=True, capture_output=True)
REF = "out/ref/zpkw.decomp.c"


def sim(path, funcs=False):
    out = sh(f"python3 -I similarity.py {REF} {path}" + (" --functions" if funcs else "")).stdout
    row = [l for l in out.split("\n") if l.startswith(os.path.basename(path))][0].split()
    return float(row[3].rstrip("%")), int(row[4]), out


# ex1
r = sh("python3 -I provlog.py out/prov-bad/log.jsonl audit")
check(r.returncode == 1 and r.stdout.count("VIOLATION") == 2 and "record 3: the implementer read a spec nobody reviewed" in r.stdout
      and "record 4: the implementer read a decompilation" in r.stdout, "ex1: the bad log has exactly the two violations", r.stdout)
tmp = tempfile.mkdtemp()
r = sh(f"bash ../../exercises/solutions/ch27/ex1-fixed-log.sh {tmp}/fixed")
a = sh(f"python3 -I provlog.py {tmp}/fixed/log.jsonl audit")
v = sh(f"python3 -I provlog.py {tmp}/fixed/log.jsonl verify")
check(r.returncode == 0 and a.returncode == 0 and "5 records, no violations" in a.stdout and v.returncode == 0, "ex1: the corrected log audits and verifies", a.stdout + v.stdout + r.stderr)
r = sh("python3 -I provlog.py out/prov/log.jsonl audit")
check(r.returncode == 0 and "6 records, no violations" in r.stdout, "ex1: the good log audits clean", r.stdout)
t = sh("python3 -I provlog.py out/prov-tamper/log.jsonl verify")
check(t.returncode == 1 and [l.split()[1] for l in t.stdout.split("\n") if l.startswith("CHANGED")] == ["3", "4", "5"], "ex1: tampering shows as CHANGED on records 3, 4, 5", t.stdout)

# the three candidates all pass (section 27.3)
r = sh("python3 -I compat.py candidates/clean/zpkw_clean.c candidates/tainted/zpkw_port.c candidates/mixed/zpkw_mixed.c")
check(r.returncode == 0 and r.stdout.count("12/12") == 3, "27.3: clean, tainted and mixed all pass 12 of 12 scenarios", r.stdout + r.stderr)

# the numbers of 27.4
pc, ac, _ = sim("candidates/clean/zpkw_clean.c")
pt, at, _ = sim("candidates/tainted/zpkw_port.c")
pm, am, out = sim("candidates/mixed/zpkw_mixed.c", True)
check((pc, ac, pt, at, pm) == (3.9, 0, 33.7, 114, 13.5), "27.4: overlap and artefacts of clean, tainted, mixed", (pc, ac, pt, at, pm))
fn = {l.split()[0]: l for l in out.split("\n") if "windows" in l}
check("91%" in fn["crc32_of"] and all(" 0%" in fn[f] for f in ("make_table", "pack_runs", "le", "be32")), "27.4: exactly one function of the mixed file overlaps (the CRC)", fn)

# ex2
fixed = "../../exercises/solutions/ch27/ex2-zpkw_mixed_fixed.c"
r = sh(f"python3 -I compat.py {fixed}")
pf, af, _ = sim(fixed)
check(r.returncode == 0 and "12/12" in r.stdout and af == 0 and pf < 10.0, "ex2: the fixed mixed file passes, has no artefacts and overlaps < 10%", (r.stdout, pf, af))

# ex3
poly = 0xEDB88320
tab = []
for n in range(256):
    c = n
    for _ in range(8):
        c = (c >> 1) ^ poly if c & 1 else c >> 1
    tab.append(c)
check(zlib.crc32(b"123456789") == 0xCBF43926 and tab[1] == 0x77073096, "ex3: the polynomial reproduces zlib's check value and the first table entry")
work = tempfile.mkdtemp()
open(f"{work}/t.txt", "w").write("hi\n")
env = {k: v for k, v in os.environ.items() if k != "ZPK_MTIME"}
subprocess.run([f"{CH23}/out/zpkw", "-2", f"{work}/a.zpk", f"{work}/t.txt"], env=env, check=True)
d = open(f"{work}/a.zpk", "rb").read()
check(d[16 + 1 + 5 + 1: 16 + 1 + 5 + 1 + 4] == bytes.fromhex("00f15365") and int.from_bytes(d[23:27], "little") == 1700000000,
      "ex3: the default time stamp bytes are 00 f1 53 65 = 1700000000", d[:30].hex())

# ex4
r = sh("python3 -I compat.py --edge candidates/clean/zpkw_clean.c")
check(r.returncode == 0 and "18/18" in r.stdout, "ex4: the clean C file agrees on all 18 scenarios", r.stdout)
r = sh("python3 -I compat.py --edge challenge/cand-c.py")
fails = re.findall(r"FAIL cand-c.py: ZPK_MTIME=('[^']*')", r.stdout)
check("13/18" in r.stdout and fails == ["''", "'abc'", "'12abc'", "'-1'", "' 7'"], "ex4: the Python candidate fails on five values", r.stdout)
got = {}
for val in ("", "abc", "12abc", "4294967296", "-1", " 7"):
    e = dict(env, ZPK_MTIME=val)
    subprocess.run([f"{CH23}/out/zpkw", "-2", f"{work}/b.zpk", f"{work}/t.txt"], env=e, check=True)
    got[val] = int.from_bytes(open(f"{work}/b.zpk", "rb").read()[23:27], "little")
check(got == {"": 0, "abc": 0, "12abc": 12, "4294967296": 0, "-1": 4294967295, " 7": 7}, "ex4: what the real writer does with each value", got)

# ex5
r = sh("python3 -I boundary.py ../../exercises/solutions/ch27/ex5-boundary.md")
check(r.returncode == 0 and "boundary: complete" in r.stdout, "ex5: the boundary statement for ZPK is complete", r.stdout)
r = sh("python3 -I boundary.py boundary-template.md")
check(r.returncode == 1 and "8 problem(s)" in r.stdout, "ex5: the template itself is refused (8 problems)", r.stdout)

# challenge
p = {c: sim(f"challenge/{c}") for c in ("cand-a.c", "cand-b.c", "cand-c.py", "cand-d.c")}
check(p["cand-b.c"][0] == 33.7 and p["cand-b.c"][1] == 0 and p["cand-a.c"][0] < 10 and p["cand-a.c"][1] == 0
      and p["cand-c.py"][0] < 1 and p["cand-d.c"][0] < 10 and p["cand-d.c"][1] >= 5,
      "challenge: b overlaps 33.7% with no artefacts, d has artefacts with low overlap, a and c are low", {k: v[:2] for k, v in p.items()})
r = sh("python3 -I compat.py challenge/cand-a.c challenge/cand-b.c challenge/cand-c.py challenge/cand-d.c")
check(r.returncode == 0 and r.stdout.count("12/12") == 4, "challenge: all four candidates pass the compatibility test", r.stdout)
_, _, outa = sim("challenge/cand-a.c", True)
mainline = [l for l in outa.split("\n") if l.strip().startswith("main")][0]
helpers = [l for l in outa.split("\n") if l.startswith("    ") and not l.strip().startswith("main")]
check(" 11%" in mainline and all(" 0%" in l for l in helpers), "challenge: candidate a's overlap is all in main(), its helpers are at 0%", outa)

# documentation exercise
d = tempfile.mkdtemp()
open(f"{d}/a", "w").write("one\n")
open(f"{d}/b", "w").write("two\n")
sh("sha256sum a b > sums", cwd=d)
open(f"{d}/a", "w").write("changed\n")
r = sh("sha256sum --check sums", cwd=d)
check(r.returncode == 1 and "a: FAILED" in r.stdout and "b: OK" in r.stdout and "WARNING: 1 computed checksum did NOT match" in r.stderr, "doc 1: --check prints FAILED for the changed file and exits 1", r.stdout + r.stderr)
open(f"{d}/a", "w").write("one\n")
os.rename(f"{d}/b", f"{d}/b.gone")
r = sh("sha256sum --check sums", cwd=d)
check(r.returncode == 1 and "b: FAILED open or read" in r.stdout, "doc 2: a missing file fails without --ignore-missing", r.stdout + r.stderr)
r = sh("sha256sum --check --ignore-missing sums", cwd=d)
check(r.returncode == 0 and r.stdout.strip() == "a: OK", "doc 2: --ignore-missing skips it and exits 0", r.stdout + r.stderr)
open(f"{d}/a", "w").write("changed\n")
r = sh("sha256sum --check --status --ignore-missing sums", cwd=d)
check(r.returncode == 1 and r.stdout == "", "doc 2: --status prints nothing, the exit status says it", r.stdout + r.stderr)

shutil.rmtree(tmp, ignore_errors=True)
shutil.rmtree(work, ignore_errors=True)
shutil.rmtree(d, ignore_errors=True)
print("failed:", failed)
sys.exit(1 if failed else 0)
