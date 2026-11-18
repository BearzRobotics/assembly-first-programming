#!/usr/bin/env python3
"""check_ch29.py - re-derive the Chapter 29 exercise answers (run `make` in the chapter directory first; it is run by `make test`)."""
import base64
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "29-writing-behavioral-specifications")
os.chdir(CH)
sys.path.insert(0, CH)
failed = 0


def sh(cmd, cwd=None):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=cwd or CH, timeout=900)


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:600])


subprocess.run(["make", "-s", "all"], cwd=CH, check=True, capture_output=True)
import speccheck  # noqa: E402
import zpkcases  # noqa: E402

# the specification, the cases, the model
spec = open("spec/curl-range-spec.md", encoding="utf-8").read()
rows = re.findall(r"^\| (R\d+) \| (\w+) \| .*? \| ([C0-9 ]*)\|$", spec, re.M)
cases = speccheck.load("cases/curl-range.jsonl")
tags = {}
for c in cases:
    for r in c["rules"]:
        tags.setdefault(r, set()).add(c["id"])
check(all(set(ids.split()) == tags.get(rid, set()) for rid, _, ids in rows), "spec: the cases column of every rule is exactly the set of cases that cite it",
      [(rid, ids, sorted(tags.get(rid, []))) for rid, _, ids in rows if set(ids.split()) != tags.get(rid, set())])
check(all((rid in tags) == (status in ("OBSERVED", "DOCUMENTED", "INCIDENTAL")) for rid, status, _ in rows if status != "UNSPECIFIED" or rid not in tags),
      "spec: every OBSERVED/DOCUMENTED/INCIDENTAL rule has a case, and ASSUMED has none")
check(f"({len(cases)} cases, recorded" in spec and len(cases) == 64 and len(rows) == 24, "spec: says 64 cases; 24 rule rows with case lists (plus 2 not-specified rows)", (len(cases), len(rows)))
r = sh("python3 -I mkcases.py --check")
check(r.returncode == 0, "cases: the committed file equals a fresh recording from the real tool", r.stdout)
r = sh("python3 -I speccheck.py")
check(r.returncode == 0 and "program: 64 of 64 cases pass, 6 incidental differ" not in r.stdout and "64 of 64" in r.stdout, "the real tool passes all 64 cases", r.stdout)
r = sh("python3 -I speccheck.py --model")
check(r.returncode == 0 and "model: 64 of 64" in r.stdout, "the model passes all 64 cases", r.stdout)
r = sh("python3 -I speccheck.py --random 600")
check(r.returncode == 0 and "600 command lines compared, 0 mismatches" in r.stdout, "random: 600 lines, the model and the tool agree", r.stdout)
r = sh("python3 -I speccheck.py --impl /bin/true")
check(r.returncode == 1 and "FAIL  C01" in r.stdout, "control: a program that does nothing fails the cases", r.stdout[:300])

# 29.3, 29.5
r = sh("python3 -I naive_vs_real.py")
check(r.stdout.count("DIFFERS") == 5 and "007                    007-                     7-" in r.stdout, "29.3: five of the ten arguments contradict the draft rule", r.stdout)
r = sh("python3 -I edges.py")
flat = {m[0]: (m[1], m[2]) for m in re.findall(r"^  -r (\S+)\s+('[^']*')\s+status (\d+)$", r.stdout, re.M) if True for m in [(m[0], m[1], m[2])]}
check(flat["-21"] == ("'0123456789abcdefghij'", "0") and flat["-22"] == ("''", "36") and flat["20-"] == ("''", "0") and flat["21-"] == ("''", "36")
      and flat["20-20"] == ("''", "0") and flat["21-30"] == ("''", "36"), "29.5: the boundaries 20/21 and 21/22", r.stdout)

# ex1
rec = speccheck.Recorder()
curl = [os.path.realpath(speccheck.DEFAULT_CURL)]
a = speccheck.observe_http(curl, ["-r", "1-2", "--range", "4-6"], rec)["range_headers"]
b = speccheck.observe_http(curl, ["--range", "4-6", "-r", "1-2"], rec)["range_headers"]
import range_model  # noqa: E402
check(a == ["Range: bytes=4-6"] and b == ["Range: bytes=1-2"] and range_model.predict_http(["-r", "1-2", "--range", "4-6"])["range_headers"] == a
      and range_model.predict_http(["--range", "4-6", "-r", "1-2"])["range_headers"] == b, "ex1: the last of -r / --range wins, and the model agrees")

# ex2
r = sh("python3 -I ../../exercises/solutions/ch29/ex2-break.py")
check("cases that fail against the broken model: C43" in r.stdout and "first random mismatch at line 265" in r.stdout, "ex2: the broken model fails exactly C43; random finds it at line 265", r.stdout)

# ex3
o1 = speccheck.observe_http(curl, ["-r", "1-2", "-H", "range: bytes=7-8"], rec)["range_headers"]
o2 = speccheck.observe_http(curl, ["-r", "1-2", "-H", "RANGE: bytes=7-8"], rec)["range_headers"]
check(o1 == ["range: bytes=7-8"] and o2 == ["RANGE: bytes=7-8"], "ex3: (c) a lower-case or upper-case Range header from -H replaces the generated one", (o1, o2))
r = sh("%s --help all" % curl[0])
check("-r, --range <range>" in r.stdout, "ex3: (f) the help text lists -r, --range <range>")
big = speccheck.observe_file(curl, ["-r", "9999999999999999999999999-"], 20)
check(big["status"] == 33, "ex3: (d) a 25-digit start gives status 33 (UNSPECIFIED: observed, not promised)", big)
check(speccheck.observe_http(curl, ["-r", "5abc"], rec)["range_headers"] == ["Range: bytes=5-"], "ex3: (e) -r 5abc sends bytes=5-")

# ex4 / ZPK
os.makedirs("out", exist_ok=True)
subprocess.run(["gcc", "-O1", "-w", "-o", "out/zclean", "../27-clean-room-principles/candidates/clean/zpkw_clean.c"], check=True)
extra = [("Z9", "Z8", ["%OUT", "sub/dir/a.txt"], {"sub/dir/a.txt": b"hi\n"}, {}),
         ("Z10", "Z5", ["-2", "%OUT", "e1", "e2"], {"e1": b"", "e2": b""}, {}),
         ("Z11", "Z3", ["-2", "%OUT", "a.txt"], {"a.txt": b"hi\n"}, {"ZPK_MTIME": "0"}),
         ("Z12", "Z3", ["-2", "%OUT", "a.txt"], {"a.txt": b"hi\n"}, {"ZPK_MTIME": "12abc"})]
real = [zpkcases.REAL]
cclean = [os.path.join(CH, "out", "zclean")]
pyc = [sys.executable, "-I", os.path.join(CH, "..", "27-clean-room-principles", "challenge", "cand-c.py")]
agree = {}
for cid, rule, args, files, env in extra:
    c = {"id": cid, "rules": [rule], "args": args, "inputs": {k: base64.b64encode(v).decode() for k, v in files.items()}, "env": env}
    agree[cid] = [zpkcases.run(x, c) for x in (real, cclean, pyc)]
same = {k: v[0] == v[1] == v[2] for k, v in agree.items()}
check(same["Z9"] and same["Z10"] and same["Z11"] and not same["Z12"] and agree["Z12"][0] == agree["Z12"][1] != agree["Z12"][2],
      "ex4: Z9-Z11 agree on all three writers; Z12 (ZPK_MTIME=12abc) separates the Python one", same)
for label, cmd in (("real", ""), ("C candidate", "out/zclean"), ("Python candidate", "python3 -I ../27-clean-room-principles/challenge/cand-c.py")):
    r = sh("python3 -I zpkcases.py check" + (f' "{cmd}"' if cmd else ""))
    check(r.returncode == 0 and "8 of 8" in r.stdout, f"29.9: the 8 ZPK cases pass on the {label} writer", r.stdout)
r = sh("python3 -I zpkcases.py check \"python3 -I -c 'import sys; sys.exit(0)'\"")
check(r.returncode == 1, "control: a writer that writes nothing fails the ZPK cases", r.stdout[:200])

# ex5 / KVP
r = sh("python3 -I kvpcases.py")
check(r.returncode == 0 and "12 of 12" in r.stdout, "29.9: 12 KVP cases pass on the C server", r.stdout)
r = sh("python3 -I kvpcases.py --server \"python3 ../24-reverse-engineering-network-protocols/kvpserver.py\"")
check(r.returncode == 0 and "12 of 12" in r.stdout, "29.9: 12 KVP cases pass on the Python server", r.stdout)
for srv in ("", " --server \"python3 ../24-reverse-engineering-network-protocols/kvpserver.py\""):
    r = sh(f"python3 -I kvpcases.py{srv} ../../exercises/solutions/ch29/ex5-kvp-cases.jsonl")
    check(r.returncode == 0 and "2 of 2" in r.stdout, f"ex5: LIST and sequence-echo cases pass ({'Python' if srv else 'C'} server)", r.stdout)
bad = tempfile.NamedTemporaryFile("w", suffix=".jsonl", delete=False)
bad.write(json.dumps({"id": "KX", "rules": [], "send": [[1, "4b56500178"]], "expect": [[128, ""]]}) + "\n")
bad.close()
r = sh(f"python3 -I kvpcases.py {bad.name}")
check(r.returncode == 1 and "FAIL  KX" in r.stdout, "control: a wrong expectation fails a KVP case", r.stdout)
os.unlink(bad.name)

# challenge
r = sh("python3 -I ../../exercises/solutions/ch29/challenge-model.py")
check(r.returncode == 0 and "300 command lines, 0 mismatches" in r.stdout, "challenge: the -C model agrees with the real tool on 300 random lines", r.stdout[-400:])
ch = open("../../exercises/solutions/ch29/challenge-spec.md").read()
t = speccheck.observe_file(curl, ["-C", "007"], 20)
u = speccheck.observe_file(curl, ["-C", "5", "-r", "2-3"], 20)
w = speccheck.observe_file(curl, ["-C", "-"], 20)
check(t["stdout"] == "789abcdefghij" and u["stderr"][1] == "curl: option -r: is badly used here" and w["stdout"] == "0123456789abcdefghij" and "D6" in ch and "D4" in ch,
      "challenge: -C 007, -C with -r (names the later option) and -C - behave as the specification says", (t, u, w))

# documentation exercise
check(speccheck.observe_http(curl, ["-r", "0-9"], rec)["range_headers"] == ["Range: bytes=0-9"], "doc 3: the generated header is `Range: bytes=0-9` (unit, one equals sign)")
r = sh("%s --help all" % curl[0])
check(bool(re.search(r"-C, --continue-at <offset>", r.stdout)), "doc 1: the help text lists -C, --continue-at <offset>")
print("failed:", failed)
sys.exit(1 if failed else 0)
