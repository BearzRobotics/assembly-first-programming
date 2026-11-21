#!/usr/bin/env python3
"""check_ch37.py - re-derive the Chapter 37 reference package: the analyst's experiments (provenance.tsv, vectors.tsv are reproducible), the clone built from the
specification, the provenance review, the copy check, and a differential test of 240,000 random lines against the stripped target. Run `make` in the chapter directory first."""
import json, os, random, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "37-project-clean-room-reimplementation")
sys.path.insert(0, HERE)
import evidence

failed = 0
TARGET = os.path.join(CH, "out", "fmtnum")
tmp = tempfile.mkdtemp(prefix="ch36")
CLONE = os.path.join(tmp, "clone")


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:600])


def sh(*cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=kw.pop("timeout", 300), **kw)


subprocess.run(["make", "-s", "-C", CH], check=True, capture_output=True)
b = sh("gcc", "-O1", "-Wall", "-Werror", "-o", CLONE, os.path.join(HERE, "implementer", "fmtnum_clone.c"))
check(b.returncode == 0, "the clone (written from spec.md) compiles without warnings", b.stderr)

# ---- the analyst's log is reproducible
sh("python3", os.path.join(HERE, "evidence.py"), "--write", os.path.join(tmp, "prov.tsv"))
sh("python3", os.path.join(HERE, "evidence.py"), "--vectors", os.path.join(tmp, "vec.tsv"))
check(open(os.path.join(tmp, "prov.tsv")).read() == open(os.path.join(HERE, "provenance.tsv")).read(), "provenance.tsv is what the 45 experiments give today (E01-E45)")
check(open(os.path.join(tmp, "vec.tsv")).read() == open(os.path.join(HERE, "vectors.tsv")).read(), "vectors.tsv is the same experiments, in full")


def run(binary, args, data):
    p = subprocess.run([binary] + args, input=data, capture_output=True, timeout=120)
    return p.stdout, p.returncode, p.stderr


# ---- the vectors against the clone
unesc = lambda s: s.replace("\\r", "\r").replace("\\n", "\n").replace("\\t", "\t").replace("\\\\", "\\")
nvec = bad = 0
for line in open(os.path.join(HERE, "vectors.tsv")).read().split("\n")[1:]:
    if not line:
        continue
    eid, args, stdin, stdout, rc = line.split("\t")
    nvec += 1
    o, r, e = run(CLONE, json.loads(args), unesc(stdin).encode("latin1"))
    if (o.decode("latin1"), r) != (unesc(stdout), int(rc)):
        bad += 1
        print("      vector", eid, "differs:", o[:60], r)
check(nvec == 45 and bad == 0, f"the clone passes the {nvec} vectors (0 differences)")

# ---- the provenance review (mechanical part), and that it can fail
R = os.path.join(CH, "kit", "review_provenance.py")
good = sh("python3", R, os.path.join(HERE, "spec.md"), os.path.join(HERE, "provenance.tsv"), os.path.join(HERE, "implementer-log.tsv"))
check(good.returncode == 0, "review_provenance.py: the reference logs pass", good.stdout)
il = open(os.path.join(HERE, "implementer-log.tsv")).read().replace("\tspec.md\tF2-F4", "\tdisassembly\tF2-F4", 1)
open(os.path.join(tmp, "il.tsv"), "w").write(il)
badr = sh("python3", R, os.path.join(HERE, "spec.md"), os.path.join(HERE, "provenance.tsv"), os.path.join(tmp, "il.tsv"))
check(badr.returncode == 1 and "FAIL  " in badr.stdout and "not permitted: ['I02']" in badr.stdout, "review_provenance.py fails an implementer row whose source is 'disassembly' (the control)", badr.stdout)
sp = open(os.path.join(HERE, "spec.md")).read().replace("(E22-E31, E43)", "")
open(os.path.join(tmp, "spec2.md"), "w").write(sp)
badr = sh("python3", R, os.path.join(tmp, "spec2.md"), os.path.join(HERE, "provenance.tsv"), os.path.join(HERE, "implementer-log.tsv"))
check(badr.returncode == 1 and "unused" in badr.stdout, "review_provenance.py fails when experiments are no longer used by any rule (the control)", badr.stdout)

# ---- the copy check
C = os.path.join(CH, "kit", "copycheck.py")
key = os.path.join(CH, "samples", "fmtnum.c")
fin = sh("python3", C, key, os.path.join(HERE, "implementer", "fmtnum_clone.c"))
r1 = sh("python3", C, key, os.path.join(HERE, "implementer", "fmtnum_clone_round1.c"))
src = open(key).read()
for a, b2 in (("neg", "negative"), ("ip", "intpart"), ("fp", "fracpart"), ("places", "decimals"), ("width", "wid"), ("sep", "sepchar"), ("roundit", "rnd")):
    src = re.sub(r"\b%s\b" % a, b2, src)
open(os.path.join(tmp, "renamed.c"), "w").write(src)
ren = sh("python3", C, key, os.path.join(tmp, "renamed.c"))
check(fin.returncode == 0 and "14.9 %" in fin.stdout and "longest shared run 28 tokens" in fin.stdout, "copycheck: the final clone: 14.9 %, longest shared run 28 tokens: no sign of copying", fin.stdout)
check(r1.returncode == 1 and "31.2 %" in r1.stdout and "longest shared run 90 tokens" in r1.stdout, "copycheck: the first version was flagged: 31.2 %, 90 tokens (the control that shows the check can fail)", r1.stdout)
check(ren.returncode == 1 and "100.0 %" in ren.stdout, "copycheck: the original's source with its variables renamed is 100 % (renaming does not hide a copy)", ren.stdout)

# ---- the differential test: random lines under 12 option sets
rnd = random.Random(36)


def digits(n):
    return "".join(rnd.choice("0123456789") for _ in range(n))


def gen_line():
    k = rnd.random()
    if k < 0.55:                                                   # a plausible number
        s = rnd.choice(["", "", "", "-", "+"])
        s += digits(rnd.choice([0, 1, 1, 2, 3, 4, 5, 6, 7, 9, 12, 20, 30, 31]))
        if rnd.random() < 0.7:
            s += "." + digits(rnd.choice([0, 1, 2, 3, 4, 5, 6, 8, 10, 30, 31]))
        if rnd.random() < 0.1:
            s = s.replace("0", "_0", 1)
        return s
    if k < 0.75:                                                   # ties and carries: a short number ending in 5, 50, 9s
        s = rnd.choice(["", "-"]) + rnd.choice(["0", "1", "2", "9", "99", "999", digits(2), digits(3)]) + "." + digits(rnd.randint(0, 3)) + rnd.choice(["5", "50", "500", "4999", "5001", "99", "995", "9995"])
        return s
    if k < 0.85:                                                   # blanks and carriage returns
        return rnd.choice(["", " ", "\t", "  "]) + rnd.choice(["12", "-3.50", "0", "1_000", "x", ""]) + rnd.choice(["", " ", "\t", "\r"])
    if k < 0.95:                                                   # junk
        return rnd.choice(["abc", "1e5", "1,000", "--1", "+-1", "1.2.3", ".", "+", "-", "0x10", "1 2", "_1", "1__0", "1_", "1_.5", "1._5", ".5.", "5..", "NaN", "inf", "١٢"]) + rnd.choice(["", "", "x"])
    j = rnd.random()                                               # the edges of the limits: 190 digits, 199 characters, 255-character pieces
    if j < 0.5:
        return rnd.choice(["", "-"]) + "0" * rnd.choice([150, 188, 189, 190, 191, 197, 198, 199]) + rnd.choice(["7", "12", "123456"])
    return rnd.choice(["5", "9", " "]) * rnd.choice([253, 254, 255, 256, 300]) + rnd.choice(["", "12", ".5"])


OPTION_SETS = [[], ["-p", "2"], ["-p", "0"], ["-p", "1", "-n"], ["-p", "3", "-z"], ["-w", "12"], ["-w", "40", "-n", "-p", "2"], ["-s", " ", "-d", ","], ["-s", ".", "-d", ",", "-p", "4"],
               ["-n", "-z", "-p", "2", "-w", "9"], ["-p", "9"], ["-s", "'", "-w", "20"]]
total = lines_n = 0
diffs = []
for opts in OPTION_SETS:
    lines = [gen_line() for _ in range(20000)]
    data = ("\r\n".join(lines) + "\n").encode("latin1", "replace") if rnd.random() < 0.0 else "\n".join(lines).encode("utf-8") + b"\n"
    a, c = run(TARGET, opts, data), run(CLONE, opts, data)
    lines_n += len(lines)
    if a != c:
        ao, co = a[0].split(b"\n"), c[0].split(b"\n")
        k = next((i for i, (x, y) in enumerate(zip(ao, co)) if x != y), None)
        diffs.append((opts, k, ao[k] if k is not None else None, co[k] if k is not None else None, a[1], c[1]))
check(lines_n == 240000 and not diffs, f"differential test: {lines_n} random lines under {len(OPTION_SETS)} option sets: 0 differences in output and status", diffs[:2])

# ---- options and error messages: complete standard error compared
arg_pool = ["-n", "-z", "-p", "-w", "-s", "-d", "2", "0", "9", "10", "-1", "x", "40", "41", ",", ".", "ab", "--", "-h", "-q", "--x", ""]
mism = []
for _ in range(400):
    args = [rnd.choice(arg_pool) for _ in range(rnd.randint(0, 5))]
    a, c = run(TARGET, args, b"1234.5\n-7\n"), run(CLONE, args, b"1234.5\n-7\n")
    if a != c:
        mism.append((args, a, c))
check(not mism, "400 random argument lists (with errors): standard output, standard error and status are identical to the target's", mism[:2])

# ---- the documentation exercise
import decimal
c_style = "%.2f" % 2.675
dec = str(decimal.Decimal("2.675").quantize(decimal.Decimal("0.01"), rounding=decimal.ROUND_HALF_EVEN))
tg = run(TARGET, ["-p", "2"], b"2.675\n")[0].decode().strip()
check((c_style, dec, tg) == ("2.67", "2.68", "2.68"), "documentation exercise: C-style '%.2f' of 2.675 is 2.67 (binary value below the tie), decimal half-even and the target give 2.68", (c_style, dec, tg))

# ---- the reports state what was measured
cr = open(os.path.join(HERE, "compat-report.md")).read()
check("240000 random lines" in cr and "45 vectors" in cr and "400 random argument lists" in cr and "0 differences" in cr, "compat-report.md quotes the counts measured here")
rr = open(os.path.join(HERE, "review-record.md")).read()
check("31.2 %" in rr and "14.9 %" in rr and "90 tokens" in rr and "28 tokens" in rr, "review-record.md quotes the copycheck figures")
import shutil
shutil.rmtree(tmp, ignore_errors=True)
print("all checks pass" if not failed else f"{failed} FAILED")
sys.exit(1 if failed else 0)
