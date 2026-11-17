#!/usr/bin/env python3
"""check_ch33.py: re-derive every answer of Chapter 33's exercises and the chapter's claims about its fixtures. Needs `make` in the chapter
(zig-out/bin/imgtool and the two controls), dosfstools, e2fsprogs and util-linux (sfdisk).  Usage: python3 -I check_ch33.py"""
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from common import CH, IMAGES, TOOL, fixtures  # noqa: E402

fails = 0


def run(cmd, cwd=HERE, timeout=1500):
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout)


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "  " + detail))
    fails += not ok


def block(name):
    return open(os.path.join(HERE, name)).read().split("```text\n", 1)[1].split("```", 1)[0]


# ---- the fixtures are valid, by the judgement of the tools that make and check file systems ----------------------------------
for img in ("fat12.img", "fat16.img", "fat32.img"):
    p = run(["fsck.fat", "-n", os.path.join(IMAGES, img)])
    check(f"fixture {img}: fsck.fat -n finds nothing wrong", p.returncode == 0 and "clusters" in p.stdout, p.stdout + p.stderr)
with tempfile.TemporaryDirectory(prefix="chk33.") as tmp:
    for img, part, start, n in (("mbr.img", 1, 2048, 65536), ("gpt.img", 1, 2048, 81920)):
        with open(os.path.join(IMAGES, img), "rb") as f, open(os.path.join(tmp, "p.img"), "wb") as g:
            f.seek(start * 512)
            g.write(f.read(n * 512))
        p = run(["fsck.fat", "-n", os.path.join(tmp, "p.img")])
        check(f"fixture {img} partition {part}: fsck.fat -n finds nothing wrong", p.returncode == 0, p.stdout + p.stderr)
for img in ("mbr.img", "gpt.img"):
    p = run(["sfdisk", "-J", os.path.join(IMAGES, img)])
    table = json.loads(p.stdout)["partitiontable"]
    mine = fixtures.TABLES[img]
    theirs = [(i + 1, int(x["start"]), int(x["size"])) for i, x in enumerate(table["partitions"])]
    check(f"fixture {img}: sfdisk -J agrees with the table the model expects ({table['label']})",
          {"dos": "mbr"}.get(table["label"], table["label"]) == mine["scheme"] and theirs == [(a, b, c) for a, b, c, *_ in mine["parts"]], str(theirs))
for img, start in (("mbr.img", 67584), ("gpt.img", 86016)):
    with tempfile.TemporaryDirectory(prefix="chk33.") as tmp, open(os.path.join(IMAGES, img), "rb") as f, open(os.path.join(tmp, "e.img"), "wb") as g:
        f.seek(start * 512)
        g.write(f.read(8192 * 512))
        g.flush()
        p = run(["e2fsck", "-fn", os.path.join(tmp, "e.img")])
        check(f"fixture {img} partition 2: e2fsck -fn finds nothing wrong", p.returncode == 0, p.stdout + p.stderr)
p = run(["file", "-s", os.path.join(IMAGES, "fat16.img")])
check("fixture fat16.img: file(1) says FAT (16 bit)", "FAT (16 bit)" in p.stdout, p.stdout)

# ---- identify agrees with fsck.fat -v ---------------------------------------------------------------------------------------
p = run(["fsck.fat", "-n", "-v", os.path.join(IMAGES, "fat16.img")])
fsck = {k: re.search(pat, p.stdout) for k, pat in (("bps", r"(\d+) bytes per logical sector"), ("bpc", r"(\d+) bytes per cluster"),
                                                  ("res", r"(\d+) reserved sectors"), ("fats", r"(\d+) FATs, 16 bit entries"),
                                                  ("fatsz", r"\(= (\d+) sectors\)"), ("clusters", r"(\d+) data clusters"))}
ident = run([TOOL, "identify", os.path.join(IMAGES, "fat16.img")]).stdout
want = {"bps": 512, "bpc": 2048, "res": 4, "fats": 2, "fatsz": 64, "clusters": 16343}
check("ex1: fsck.fat -v reports the numbers the exercise decodes", all(fsck[k] and int(fsck[k].group(1)) == v for k, v in want.items()),
      str({k: m and m.group(1) for k, m in fsck.items()}))
check("ex1: imgtool identify reports the same", all(s in ident for s in ("sectors per cluster: 4", "reserved sectors: 4", "fats: 2", "sectors per fat: 64", "data clusters: 16343")), ident)
for ex, script in (("ex1", "ex1_bpb.py"), ("ex2", "ex2_chain.py"), ("ex3", "ex3_lfn.py"), ("ex4", "ex4_deleted.py"), ("doc", "doc_names.py")):
    p = run(["python3", "-I", script])
    ans = "doc-answers.md" if ex == "doc" else f"{ex}-answer.md"
    check(f"{ex}: output equals the answer file", p.stdout == block(ans), p.stdout + p.stderr)
p = run(["mkfs.fat", "-C", "-F", "16", "-s", "4", "--invariant", os.path.join(tempfile.mkdtemp(prefix="chk33."), "x.img"), "8192"])
check("doc: mkfs.fat refuses FAT16 with too few clusters", "Not enough or too many clusters" in p.stderr, p.stderr)
p = run(["python3", "-I", "challenge_accept.py"])
check("challenge: stat patch passes the new cases and the 154 old ones", p.stdout == block("challenge-stat.md"), p.stdout + p.stderr)

# ---- the chapter's claims about the suite --------------------------------------------------------------------------------
for label, cmd in (("the reference passes all 154 cases", ["python3", "-I", "accept.py", "-q"]),
                   ("the Python implementation passes all 154 cases", ["python3", "-I", "accept.py", "-q", "--tool", "alt/imgtool"])):
    p = run(cmd, cwd=CH)
    check("suite: " + label, p.returncode == 0 and "154 of 154 cases pass" in p.stdout, p.stdout[-300:])
for ctl, expect_fail in (("imgtool-contiguous", 13), ("imgtool-deleted", 15)):
    p = run(["python3", "-I", "accept.py", "-q", "--tool", f"zig-out/bin/{ctl}"], cwd=CH)
    check(f"suite: the control {ctl} is rejected (it fails {expect_fail} cases)", p.returncode == 1 and p.stdout.count("FAIL") == expect_fail, p.stdout[-200:])
sys.exit(1 if fails else 0)
