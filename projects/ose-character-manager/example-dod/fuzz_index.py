#!/usr/bin/env python3
"""fuzz_index.py - random sessions that exercise the finished program's hash index, four ways.

Usage: python3 -I fuzz_index.py STAGE REFERENCE CONTROL
   STAGE      ./character                         (the finished program, with the hash index of Chapter 17)
   REFERENCE  ../ch16-columns/character           (the linear search the index replaces)
   CONTROL    ./character_indexbug                (a debug build with one deliberate bug: removal does not shift the later rows)

1. The same random session (adds with duplicate and differently-cased names, removals by name, undo, finds, renames, list)
   must print EXACTLY the same text from STAGE and REFERENCE (apart from the menu lines of save, load and x).
2. The same session with an `x` after every command: every `x` must report "Index check: consistent".
3. Sessions with SAVE and LOAD (good files, a missing file, a rejected file), with an `x` after every command: the index must
   stay consistent, and a load must replace it as a whole (the entry count must equal the party's size).
4. The CONTROL must be caught: its output must differ from the reference, or an `x` must report INCONSISTENT, in nearly every session.
"""
import random
import subprocess
import sys

stage, ref, control = sys.argv[1:4]
POOL = ["Alder", "Briar", "Cedar", "Dogwood", "Elm", "Fennel", "Gorse", "Hazel", "Ivy", "Juniper", "Kestrel", "Linden",
        "Brannoc Thistledown", "Isolde Verrane", "Pip Underbough", "Zenobar the Grey"]
MENU_X = "x) Name index statistics"
MENU_EXTRA = ("x) Name index statistics", "s) Save the party to a file", "l) Load a party from a file")   # lines the earlier stage has not got


def case_twist(rng, s):
    return "".join(c.swapcase() if rng.random() < 0.3 else c for c in s)


def session(seed, n, with_x):
    rng = random.Random(seed)
    lines, xs = [], 0
    for _ in range(n):
        r = rng.random()
        name = rng.choice(POOL)
        if r < 0.28:
            block = ["7", name if rng.random() < 0.5 else case_twist(rng, name)]      # often a duplicate of an earlier name
        elif r < 0.50:
            block = ["r", case_twist(rng, name)]
        elif r < 0.62:
            block = ["u"]
        elif r < 0.78:
            block = ["6", case_twist(rng, name)]
        elif r < 0.88:
            block = ["9", str(rng.randint(1, 6)), "3", case_twist(rng, rng.choice(POOL))]   # choose a character, rename it
        else:
            block = ["8"]
        lines += block
        if with_x:
            lines.append("x")
            xs += 1
    lines += (["x"] if with_x else []) + ["q"]
    return "\n".join(lines) + "\n", xs + (1 if with_x else 0)


def run(prog, text):
    p = subprocess.run([prog], input=text, capture_output=True, text=True, errors="replace", timeout=30)
    return p.stdout + ("\nCRASHED (INCONSISTENT)\n" if p.returncode not in (0,) else "")


failed = 0
SEEDS = range(1, 11)
for seed in SEEDS:
    text, _ = session(seed, 300, False)
    a = [l for l in run(stage, text).split("\n") if l not in MENU_EXTRA]
    b = run(ref, text).split("\n")
    if a != b:
        failed += 1
        first = next(i for i, (x, y) in enumerate(zip(a, b)) if x != y)
        print(f"FAIL  seed {seed}: the output differs from ch16-columns at line {first}: {a[first]!r} against {b[first]!r}")
    else:
        print(f"pass  seed {seed}: 300 random commands, {len(b)} output lines identical to ch16-columns (the menu lines of save, load and x apart)")
print("--- consistency, `x` after every command")
for seed in SEEDS:
    text, xs = session(seed, 300, True)
    out = run(stage, text).split("\n")
    good = sum(1 for l in out if l.endswith("Index check: consistent"))
    bad = sum(1 for l in out if "INCONSISTENT" in l)
    if good == xs and bad == 0:
        print(f"pass  seed {seed}: {xs} index checks, all consistent")
    else:
        failed += 1
        print(f"FAIL  seed {seed}: {good} of {xs} checks consistent, {bad} inconsistent")
print("--- save and load, `x` after every command")
import os, tempfile
def session_files(seed, n, d):
    rng = random.Random(1000 + seed)
    lines, checks = [], 0
    for _ in range(n):
        r = rng.random()
        name = rng.choice(POOL)
        if r < 0.25:
            block = ["7", name if rng.random() < 0.5 else case_twist(rng, name)]
        elif r < 0.45:
            block = ["r", case_twist(rng, name)]
        elif r < 0.55:
            block = ["u"]
        elif r < 0.68:
            block = ["s", os.path.join(d, f"save{rng.randint(1, 3)}.ini")]
        elif r < 0.85:
            block = ["l", os.path.join(d, f"save{rng.randint(1, 3)}.ini")]      # a file saved earlier, or none yet
        elif r < 0.90:
            block = ["l", os.path.join(d, "missing.ini")]
        else:
            block = ["6", case_twist(rng, name)]
        lines += block + ["x"]
        checks += 1
    return "\n".join(lines + ["x", "q"]) + "\n", checks + 1
for seed in SEEDS:
    with tempfile.TemporaryDirectory() as d:
        text, xs = session_files(seed, 120, d)
        out = run(stage, text)
        good = out.count("Index check: consistent")
        bad = out.count("INCONSISTENT")
        # the count of entries must be the party's size at that moment: after "Loaded N characters" the next x says N entries
        import re
        pairs = re.findall(r"Loaded (\d+) characters from[^\n]*\n(?:(?!Name index)[^\n]*\n)*?[^\n]*Name index: (\d+) entries", out)
        mismatch = [p for p in pairs if p[0] != p[1]]
        if good == xs and bad == 0 and not mismatch:
            print(f"pass  seed {seed}: {xs} index checks, all consistent; {len(pairs)} loads each followed by an index of the same size")
        else:
            failed += 1
            print(f"FAIL  seed {seed}: {good} of {xs} consistent, {bad} inconsistent, load/index size mismatches {mismatch[:3]}")
print("--- control: removal that does not shift the later rows must be caught")
caught = 0
for seed in SEEDS:
    text, xs = session(seed, 300, True)
    plain, _ = session(seed, 300, False)
    out = run(control, text)
    out_plain = [l for l in run(control, plain).split("\n") if l != MENU_X]
    differs = out_plain != run(ref, plain).split("\n")
    if "INCONSISTENT" in out or differs:
        caught += 1
print(f"{'pass' if caught >= 9 else 'FAIL'}  the control was caught in {caught} of {len(SEEDS)} sessions (at least 9 required)")
if caught < 9:
    failed += 1
sys.exit(1 if failed else 0)
