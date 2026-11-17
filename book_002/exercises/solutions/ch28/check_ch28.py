#!/usr/bin/env python3
"""check_ch28.py - re-derive the Chapter 28 exercise answers (run `make` in the chapter directory first; it is run by `make test`)."""
import base64
import json
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "28-designing-a-clean-room-workflow")
PROV = os.path.join(CH, "..", "27-clean-room-principles", "provlog.py")
os.chdir(CH)
failed = 0


def sh(cmd, cwd=None, env=None):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=cwd or CH, timeout=600, env=env)


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:600])


subprocess.run(["make", "-s"], cwd=CH, check=True, capture_output=True)
ENV = dict(os.environ, PROV_DATE="2026-03-03")

# the story itself
story = open("out/story.txt").read()
check("airlock: REFUSED range-spec-leaky.md (5 problem(s))" in story and "airlock: promoted range-spec-v0.md" in story
      and "NOT exported spec/range-spec-v0.md (promoted=True, reviewed=False" in story and "exported 1 spec file(s) ['range-spec-v0.md']" in story
      and story.rstrip().endswith("VERDICT: PASS"), "story: leaky draft refused, clean draft promoted, early export empty, signed export sends one, review PASS")
pk = sorted(os.path.relpath(os.path.join(r, f), "out/package") for r, _, fs in os.walk("out/package") for f in fs)
check(pk == ["BOUNDARY.md", "public/SOURCES.txt", "public/curl-help-range.txt", "spec/range-spec-v0.md"], "story: the package holds exactly four files", pk)

# ex1
recs = [json.loads(l) for l in open("out/project/provenance.jsonl")]
seq = [(r["role"], r["action"], r["kind"]) for r in recs]
check(seq == [("analyst", "observed", "binary"), ("analyst", "observed", "transcript"), ("analyst", "read", "disassembly"), ("analyst", "wrote", "notes"),
              ("analyst", "read", "public-doc"), ("analyst", "promoted", "spec"), ("reviewer", "reviewed", "spec"), ("implementer", "read", "spec"),
              ("implementer", "read", "public-doc"), ("implementer", "wrote", "code")], "ex1: the ten records, in order", seq)
t = tempfile.mkdtemp()
shutil.copytree("out/project", f"{t}/p")
lines = open(f"{t}/p/provenance.jsonl").read().split("\n")
open(f"{t}/p/provenance.jsonl", "w").write("\n".join(l for i, l in enumerate(lines) if i != 6))   # record 7 (the reviewer's)
r = sh(f"python3 -I review.py {t}/p {t}/p/impl")
check(r.returncode == 1 and "FAIL  audit" in r.stdout and "FAIL  spec files" in r.stdout and "the implementer read a spec nobody reviewed" in r.stdout,
      "ex1: without the reviewer's record both the audit and the spec-file checks fail", r.stdout)

# ex2
here = "../../exercises/solutions/ch28"
r = sh(f"python3 -I airlock.py lint {here}/ex2-leak-draft.md")
check(r.returncode == 0 and "lint: clean" in r.stdout, "ex2: the leaky draft passes the lint", r.stdout)
r = sh(f"python3 -I {here}/ex2-lintrule.py {here}/ex2-leak-draft.md")
check(r.returncode == 1 and r.stdout.count("memory layout") == 2, "ex2: the proposed rule triggers twice", r.stdout)
r = sh(f"python3 -I {here}/ex2-lintrule.py demo/drafts/range-spec-v0.md")
check(r.returncode == 0, "ex2: and does not trigger on range-spec-v0.md")

# ex3
shutil.rmtree(f"{t}/p")
shutil.copytree("out/project", f"{t}/p")
open(f"{t}/p/spec/range-spec-v0.md", "a").write("| R6 | later -r wins |\n")
r = sh(f"python3 -I airlock.py export {t}/p {t}/pk1")
check("NOT exported spec/range-spec-v0.md (promoted=False, reviewed=False" in r.stdout and "exported 0 spec file(s)" in r.stdout, "ex3: export refuses the edited spec", r.stdout)
r = sh(f"python3 -I review.py {t}/p {t}/p/impl")
check(r.returncode == 1 and r.stdout.count("CHANGED") >= 3, "ex3: the review fails with CHANGED records", r.stdout)
shutil.copy("out/project/analysis/drafts/range-spec-v0.md", f"{t}/p/spec/range-spec-v0.md")
r = sh(f"python3 -I airlock.py export {t}/p {t}/pk2")
check("exported 1 spec file(s)" in r.stdout, "ex3: restoring the file from the draft makes it exportable again", r.stdout)
d = open("out/project/analysis/drafts/range-spec-v0.md").read() + "| R6 | If `-r` is given twice, the later one is used (see transcript T2). |\n"
open(f"{t}/p/analysis/drafts/range-spec-v0.1.md", "w").write(d)
r1 = sh(f"python3 -I airlock.py promote {t}/p {t}/p/analysis/drafts/range-spec-v0.1.md", env=ENV)
r2 = sh(f"python3 -I airlock.py sign {t}/p range-spec-v0.1.md read against T2", env=ENV)
r3 = sh(f"python3 -I airlock.py export {t}/p {t}/pk3")
check(r1.returncode == 0 and r2.returncode == 0 and "exported 2 spec file(s)" in r3.stdout, "ex3: a new version is a new file: both versions export", r1.stdout + r2.stdout + r3.stdout)
subprocess.run([sys.executable, "-I", PROV, f"{t}/p/provenance.jsonl", "add", "implementer", "read", "spec", "spec/range-spec-v0.1.md"], env=ENV, check=True, capture_output=True)
r = sh(f"python3 -I review.py {t}/p {t}/p/impl")
check(r.returncode == 0 and "VERDICT: PASS" in r.stdout, "ex3: the project with a superseding version reviews PASS", r.stdout)

# implcheck on the five implementations
for impl, want in (("demo/impl-clean", 0), ("out/variants/impl-copied", 1), ("out/variants/impl-comment", 1), ("demo/impl-ids", 1), ("demo/impl-strings", 1)):
    r = sh(f"python3 -I implcheck.py out/project {impl}")
    check(r.returncode == want, f"implcheck: {impl} -> {'clean' if want == 0 else 'findings'}", r.stdout)
r = sh("python3 -I implcheck.py out/project out/variants/impl-copied")
check("copy: range.s is identical to analysis/disasm/range.s" in r.stdout and "46 line(s)" in r.stdout, "implcheck: the copied disassembly is found, 46 lines", r.stdout)
r = sh("python3 -I implcheck.py out/project demo/impl-ids")
check("FUN_0018ac50" in r.stdout and "subject bytes" in r.stdout, "implcheck: impl-ids has decompiler names and the pasted signature", r.stdout)
r = sh("python3 -I implcheck.py out/project demo/impl-strings")
check('"range end/step overflow" occurs in curl' in r.stdout, "implcheck: impl-strings has the message only the binary knows", r.stdout)

# ex4
r = sh(f"python3 -I implcheck.py out/project {here}/ex4-evasion")
check(r.returncode == 0, "ex4: the base64 variant passes implcheck.py (the evasion works)", r.stdout)
sig = base64.b64decode("8w8e+kFWU0iD7Dhk")
check(sig in open("out/project/analysis/subject/curl", "rb").read() and len(sig) == 12, "ex4: and the decoded 12 bytes occur in the subject binary", sig.hex())
r = sh(f"python3 -I {here}/ex4-detect.py out/project {here}/ex4-evasion")
check(r.returncode == 1 and "decodes to 12 bytes" in r.stdout, "ex4: ex4-detect.py catches it", r.stdout)
r = sh(f"python3 -I {here}/ex4-detect.py out/project demo/impl-clean")
check(r.returncode == 0, "ex4: and does not flag the clean implementation")

# ex5
r = sh(f"python3 -I {here}/ex5-pathaudit.py out/challenge/provenance.jsonl")
check(r.returncode == 1 and "record 11" in r.stdout and "analysis/notes/range-notes.md" in r.stdout, "ex5: pathaudit catches the mislabelled record 11 of the challenge project", r.stdout)
r = sh(f"python3 -I {here}/ex5-pathaudit.py out/project/provenance.jsonl")
check(r.returncode == 0, "ex5: and the finished project is clean")
r = sh("python3 -I ../27-clean-room-principles/provlog.py out/challenge/provenance.jsonl audit")
check(r.returncode == 1 and "record 11" in r.stdout, "ex5: (provlog audit catches record 11 as well, by hash: the notes were never promoted)", r.stdout)

# challenge
r = sh("python3 -I review.py out/challenge out/challenge/impl")
want = ["FAIL  provenance", "CHANGED    6 spec/range-spec-v0.md", "FAIL  audit", "VIOLATION record 11", "FAIL  spec files", "extra-hints.md: promoted=False",
        "FAIL  impl", 'subject string: range_impl.py:23: "bad range specification"']
check(r.returncode == 1 and all(w in r.stdout for w in want) and "PASS  boundary" in r.stdout, "challenge: four problems found by the review (boundary passes)", r.stdout)

# documentation exercise: chmod
d = tempfile.mkdtemp()
os.makedirs(f"{d}/dir")
open(f"{d}/dir/secret", "w").write("s")
os.chmod(f"{d}/dir", 0o100)
ok1 = open(f"{d}/dir/secret").read() == "s"
try:
    os.listdir(f"{d}/dir")
    ok1 = False
except PermissionError:
    pass
os.chmod(f"{d}/dir", 0o400)
ok2 = os.listdir(f"{d}/dir") == ["secret"]
try:
    open(f"{d}/dir/secret")
    ok2 = False
except PermissionError:
    pass
os.chmod(f"{d}/dir", 0o700)
check(ok1 and ok2, "doc 2: x lets you open a known name, r lets you list; neither does the other's job (owner bits, one user)")
os.makedirs(f"{d}/tree/sub")
open(f"{d}/tree/sub/f.txt", "w").write("x")
os.chmod(f"{d}/tree/sub/f.txt", 0o600)
sh("chmod -R a+rX tree", cwd=d)
m_dir = os.stat(f"{d}/tree/sub").st_mode & 0o777
m_file = os.stat(f"{d}/tree/sub/f.txt").st_mode & 0o777
check(m_file == 0o644 and m_dir & 0o111 == 0o111, "doc 1: a+rX makes directories searchable and leaves a plain file non-executable", (oct(m_dir), oct(m_file)))
sh("chmod -R go-rwx tree", cwd=d)
check(os.stat(f"{d}/tree/sub/f.txt").st_mode & 0o777 == 0o600 and os.stat(f"{d}/tree").st_mode & 0o077 == 0, "doc 1: go-rwx leaves only the owner's bits")
shutil.rmtree(t, ignore_errors=True)
shutil.rmtree(d, ignore_errors=True)
print("failed:", failed)
sys.exit(1 if failed else 0)
