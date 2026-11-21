#!/usr/bin/env python3 -I
"""difftest.py - differential testing: the reference and an implementation get the same generated cases; status, standard output
and standard error must be identical.  Every generated case carries at most one 'special' tag (the feature the generator injected),
so a difference can be attributed to a feature.  Differences listed in deviations.json (matched by tag) are reported as known.

  difftest.py [--impl COMMAND] [--seed N] [--count N] [--show K] [--no-known]
Prints a table by tag and, with --show, the first K differing cases of each tag.  Exit status 1 if there are unexplained differences."""
import argparse
import json
import os
import random
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import common

WORDS = ["a", "bb", "ccc", "item", "bolt", "washer", "x", "zz", "alpha", "beta-gamma", "n", "key", "value", "longer-field"]
NUMS = ["0", "7", "12", "-3", "100", "2048", "-45", "5", "31"]
TAGS = ["plain", "optstyle", "wbad", "usage", "filearg", "cr", "nul", "utf8", "badutf8", "limit", "emptycell", "hdrblank"]


def table(rng, sep=b"\t", numeric_col=True):
    ncols = rng.randint(1, 4)
    nrows = rng.randint(0, 8)
    kinds = [rng.choice(["word", "num"]) for _ in range(ncols)]
    rows = []
    for _ in range(nrows):
        if rng.random() < 0.1:
            rows.append(b"")
            continue
        n = ncols if rng.random() < 0.8 else rng.randint(1, ncols)
        row = []
        for j in range(n):
            if rng.random() < 0.07:
                row.append("")
            else:
                row.append(rng.choice(WORDS) if kinds[j] == "word" else rng.choice(NUMS))
        rows.append(sep.join(f.encode() for f in row))
    return rows


def make_case(rng):
    tag = rng.choice(TAGS) if rng.random() < 0.7 else "plain"
    sep = b"\t"
    argv = []
    if rng.random() < 0.15:
        sep = rng.choice([b",", b":", b"|"])
        argv += ["-s", sep.decode()]
    rows = table(rng, sep)
    eol = b"\n"
    final_nl = rng.random() < 0.85
    flags = []
    if rng.random() < 0.4:
        flags.append("-r")
    if rng.random() < 0.3:
        flags.append("-H")
    if rng.random() < 0.3:
        flags += ["-w", str(rng.randint(0, 8))]
    argv += flags
    fname = None

    if tag == "optstyle":
        style = rng.choice(["glued", "bundle", "after", "dashdash"])
        if style == "glued":
            argv = ["-w%d" % rng.randint(1, 6), "-s" + sep.decode()]
        elif style == "bundle":
            argv = ["-rH"]
        elif style == "after":
            fname = "a.tsv"
            argv = ["a.tsv"] + (flags or ["-r"])
            rows = []
        else:
            fname = "a.tsv"
            argv = flags + ["--", "a.tsv"]
            rows = []
    elif tag == "wbad":
        argv = [a for a in argv if a != "-w"]
        argv = [a for a in argv if not a.isdigit()]
        argv += ["-w", rng.choice(["abc", "3x", " 3", "", "x9", "4.5"])]
    elif tag == "usage":
        argv = rng.choice([["-x"], ["-w"], ["-s"], ["-s", "ab"], ["-w", "-4"], ["a.tsv", "a.tsv"], ["-q", "-s", "ab"], ["-s", "ab", "-q"], ["--"], ["-"], ["--x"]])
    elif tag == "filearg":
        fname = rng.choice(["a.tsv", "missing", "dir", "-"])
        argv = argv + [fname]
        if fname != "-":
            rows = []
    elif tag == "cr":
        if rng.random() < 0.5:
            eol = b"\r\n"
        elif rows:
            k = rng.randrange(len(rows))
            rows[k] = rows[k].replace(b"a", b"a\r", 1) if b"a" in rows[k] else rows[k] + b"\r" + b"b"
    elif tag == "nul":
        if rows:
            k = rng.randrange(len(rows))
            at = rng.randint(0, len(rows[k]))
            rows[k] = rows[k][:at] + b"\0" + rows[k][at:]
        else:
            rows = [b"a\0b"]
    elif tag == "utf8":
        if rows:
            k = rng.randrange(len(rows))
            rows[k] = rows[k] + rng.choice(["é", "日本", "ß", "→x"]).encode()
        else:
            rows = ["é".encode()]
    elif tag == "badutf8":
        k = rng.randrange(len(rows)) if rows else 0
        bad = rng.choice([b"\xff", b"\xc3", b"\x80\x81", b"\xe2\x82"])
        if rows:
            rows[k] = rows[k] + bad
        else:
            rows = [b"q" + bad]
    elif tag == "limit":
        n = rng.choice([4094, 4095, 4096, 4097])
        line = b"a" * n
        shape = rng.choice(["plain", "cr", "nul", "sep"])
        if shape == "cr":
            line = line[:-1] + b"\r"
        elif shape == "nul":
            line = b"b\0" + line[2:]
        elif shape == "sep":
            line = line[: n // 2] + sep + line[n // 2 + 1:]
        pos = rng.randint(0, len(rows))
        rows.insert(pos, line)
    elif tag == "emptycell":
        argv = [a for a in argv if a != "-r"] + ["-r"]
        rows = [b"1" + sep + b"x", b"" + sep + b"y", b"22" + sep + b"z"][: rng.randint(2, 3)] + ([b"3"] if rng.random() < 0.5 else [])
    elif tag == "hdrblank":
        argv = [a for a in argv if a != "-H"] + ["-H"]
        rows = [b""] + rows
    stdin = eol.join(rows) + (eol if final_nl and rows else b"")
    return {"tag": tag, "argv": argv, "stdin": stdin}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--impl", default="impl/tabfmt.py")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--count", type=int, default=2000)
    ap.add_argument("--show", type=int, default=0)
    ap.add_argument("--no-known", action="store_true")
    a = ap.parse_args()
    impl = common.command(a.impl) if " " in a.impl or not a.impl.endswith(".py") else [sys.executable, "-I", os.path.join(HERE, a.impl)]
    known = {} if a.no_known else {d["tag"]: k for k, d in json.load(open(os.path.join(HERE, "deviations.json"))).items()}
    rng = random.Random(a.seed)
    d = common.workdir()
    stats = {t: [0, 0, []] for t in TAGS}
    for _ in range(a.count):
        c = make_case(rng)
        r = common.run(common.REF, c["argv"], c["stdin"], cwd=d)
        i = common.run(impl, c["argv"], c["stdin"], cwd=d)
        s = stats[c["tag"]]
        s[0] += 1
        if r != i:
            s[1] += 1
            s[2].append((c, r, i))
    shutil.rmtree(d)
    print("difftest: seed=%d cases=%d" % (a.seed, a.count))
    print("%-10s %6s %6s  %s" % ("feature", "cases", "differ", "status"))
    unexplained = 0
    for t in TAGS:
        n, bad, ex = stats[t]
        if bad == 0:
            status = "ok"
        elif t in known:
            status = "known deviation " + known[t]
        else:
            status = "UNEXPLAINED"
            unexplained += bad
        print("%-10s %6d %6d  %s" % (t, n, bad, status))
        for c, r, i in ex[: a.show]:
            print("    argv=%r stdin=%r" % (c["argv"], c["stdin"][:60] + (b"..." if len(c["stdin"]) > 60 else b"")))
            print("    ref  rc=%d out=%r err=%r" % (r[0], r[1][:70], r[2][:70]))
            print("    impl rc=%d out=%r err=%r" % (i[0], i[1][:70], i[2][:70]))
    print("unexplained differences: %d" % unexplained)
    return 1 if unexplained else 0


if __name__ == "__main__":
    sys.exit(main())
