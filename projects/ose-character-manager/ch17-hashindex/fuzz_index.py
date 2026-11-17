#!/usr/bin/env python3
"""fuzz_index.py - random sessions that exercise the hash index, three ways.

Usage: python3 -I fuzz_index.py STAGE REFERENCE CONTROL
   STAGE      ./character                         (this stage, with the hash index)
   REFERENCE  ../ch16-columns/character           (the linear search it replaces)
   CONTROL    ./character_indexbug                (the stage with one deliberate bug: removal does not shift the later rows)

1. The same random session (adds with duplicate and differently-cased names, removals by name, undo, finds, renames, list)
   must print EXACTLY the same text from STAGE and REFERENCE (apart from the new menu line).
2. The same session with an `x` after every command: every `x` must report "Index check: consistent".
3. The CONTROL must be caught: its output must differ from the reference, or an `x` must report INCONSISTENT, in nearly every session.
"""
import random
import subprocess
import sys

stage, ref, control = sys.argv[1:4]
POOL = ["Alder", "Briar", "Cedar", "Dogwood", "Elm", "Fennel", "Gorse", "Hazel", "Ivy", "Juniper", "Kestrel", "Linden",
        "Brannoc Thistledown", "Isolde Verrane", "Pip Underbough", "Zenobar the Grey"]
MENU_X = "x) Name index statistics"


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
    a = [l for l in run(stage, text).split("\n") if l != MENU_X]
    b = run(ref, text).split("\n")
    if a != b:
        failed += 1
        first = next(i for i, (x, y) in enumerate(zip(a, b)) if x != y)
        print(f"FAIL  seed {seed}: the output differs from ch16-columns at line {first}: {a[first]!r} against {b[first]!r}")
    else:
        print(f"pass  seed {seed}: 300 random commands, {len(b)} output lines identical to ch16-columns")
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
