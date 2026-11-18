#!/usr/bin/env python3
"""check_ch20.py - build and check every Chapter 20 exercise solution (run from anywhere).
  ex1  trace counts (the answer is in ANSWERS.md)          ex2-cutoff.sh   the quicksort cutoff, checked against the model
  ex3-median.asm       median by counting, no sorting       ex4-two-keys.asm   level then name with two stable passes
  ex5-bitset-subset.asm  subset and equal on bitsets       ex6-count-equal.asm   upper_bound - lower_bound
  challenge-radix.asm  radix sort of 32-bit numbers         doc-bitops.asm   TZCNT, BSF and BT, as the manual describes them
"""
import bisect
import os
import random
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
LIB = os.path.join(ROOT, "projects", "ose-character-manager", "lib")
CH20 = os.path.join(ROOT, "chapters", "20-sorting-and-bitsets")
sys.path.insert(0, CH20)
import model_sorts as m  # noqa: E402

tmp = tempfile.mkdtemp()
failed = 0


def build(src, *defs):
    base = os.path.splitext(os.path.basename(src))[0] + "".join("_" + d.replace("=", "") for d in defs)
    obj, exe = os.path.join(tmp, base + ".o"), os.path.join(tmp, base)
    cmd = ["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-g", "-I", LIB, "-I", CH20]
    for d in defs:
        cmd += ["--defsym", d]
    subprocess.run(cmd + ["-o", obj, src if os.path.isabs(src) else os.path.join(HERE, src)], check=True)
    subprocess.run(["ld", "-o", exe, obj], check=True)
    return exe


def run(exe, text=""):
    return subprocess.run([exe], input=text, capture_output=True, text=True, timeout=60).stdout


def check(ok, what):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    failed += not ok


rng = random.Random(20)

# ---- ex1: ./trace on three 16-number inputs (needs `make` in the chapter directory)
trace = os.path.join(CH20, "trace")
if not os.path.exists(trace):
    subprocess.run(["make", "-s", "-C", CH20, "trace"], check=True, stdout=subprocess.DEVNULL)


def trace_events(nums):
    out = subprocess.run([trace], input="q " + " ".join(map(str, nums)) + "\n", capture_output=True, text=True).stdout.splitlines()
    return [l for l in out if l.startswith("E2")], [l for l in out if l.startswith("E3")]


s_ev, s_end = trace_events(range(16))
e_ev, e_end = trace_events([5] * 16)
r_ev, r_end = trace_events(range(15, -1, -1))
out1 = subprocess.run(["sh", os.path.join(HERE, "ex1-trace-counts.sh")], capture_output=True, text=True).stdout.split("\n")[:-1]
check(out1 == ["sorted: 0 swaps, pivot placed at index 7", "equal: 6 swaps, pivot placed at index 7", "reversed: 6 swaps, pivot placed at index 8"], "ex1-trace-counts.sh prints the three lines of ANSWERS.md")
check(len(s_ev) == 0 and s_end[0].split()[3] == "7", "ex1: sorted input: no swaps at all, and the pivot lands at index 7, in the middle")
check(len(e_ev) == 6 and e_end[0].split()[3] == "7", "ex1: equal elements: 6 swaps, and the pivot still lands in the middle (the scans stop on equal elements)")
check(len(r_ev) == 6 and r_end[0].split()[3] == "8", "ex1: reversed input: 6 swaps, the pivot at index 8 (in the middle again)")

# ---- ex2: each cutoff against the model
a = os.path.join(HERE, "ex2-cutoff.sh")
out = subprocess.run(["sh", a], capture_output=True, text=True).stdout
want = []
for cutoff in (3, 12, 64, 2000):
    m.CUTOFF = cutoff
    data, r = [], 12345
    for _ in range(2000):
        r = (r * 1664525 + 1013904223) & 0xFFFFFFFF
        data.append(r >> 8)
    want.append(f"cutoff {cutoff}: compares {m.quick(data, 0, 1999)}")
m.CUTOFF = 12
check(out.strip().split("\n") == want, "ex2: comparisons for cutoffs 3, 12, 64 and 2000 equal the model's (" + "; ".join(w.split(": ")[1].replace("compares ", "") for w in want) + ")")

# ---- ex3: median by counting
exe = build("ex3-median.asm")
lines, expect = [], []
for _ in range(300):
    n = rng.choice([0, 1, 2, 3, 4, 5, 10, 11, 100, rng.randint(0, 500)])
    v = [rng.randint(0, 255) if rng.random() < 0.7 else rng.choice([0, 255]) for _ in range(n)]
    lines.append(" ".join(map(str, v)))
    expect.append("no numbers" if n == 0 else f"median {sorted(v)[(n - 1) // 2]}")
check(run(exe, "\n".join(lines) + "\n").split("\n")[:-1] == expect, "ex3: median by counting equals the median of the sorted list (300 random lines, 0 to 500 numbers)")

# ---- ex4: two keys
exe = build("ex4-two-keys.asm")
levels = [2, 1, 3, 1, 2, 1, 3, 2, 1, 2]
names = ["Zenobar", "Pip", "Brannoc", "alder", "Isolde", "Zed", "Aldous", "bree", "Mara", "Cedric"]
right = sorted(range(10), key=lambda i: (levels[i], names[i].lower()))
wrong = sorted(range(10), key=lambda i: levels[i])
want = ["level, then name (two stable passes):"] + [f"{levels[i]} {names[i]}" for i in right] + \
       ["WRONG (the second pass restarted from 0..n-1, so the names are not in order):"] + [f"{levels[i]} {names[i]}" for i in wrong]
check(run(exe).split("\n")[:-1] == want, "ex4: level-then-name equals sorted by (level, lower-case name); the restarted second pass is only in level order")

# ---- ex5: subset and equal
exe = build("ex5-bitset-subset.asm")
lines, expect = [], []
for _ in range(400):
    n = rng.choice([0, 1, 5, 63, 64, 65, 127, 128, 129, rng.randint(0, 300)])
    x = [rng.randint(0, 1) for _ in range(n)]
    mode = rng.random()
    y = list(x) if mode < 0.25 else [b | rng.randint(0, 1) for b in x] if mode < 0.6 else [rng.randint(0, 1) for _ in range(n)]
    if mode < 0.1 and n:
        y[rng.randrange(n)] ^= 1
    sx, sy = "".join(map(str, x)), "".join(map(str, y))
    lines.append(f"{sx} {sy}")
    expect.append("subset %s equal %s" % ("yes" if all(p <= q for p, q in zip(x, y)) else "no", "yes" if x == y else "no"))
got = run(exe, "\n".join(lines) + "\n").split("\n")[:-1]
check(got == expect, "ex5: subset and equal agree with the model (400 random pairs of rows, 0 to 300 bits, across word boundaries)")

# ---- ex6: count equal
exe = build("ex6-count-equal.asm")
lines, expect = [], []
for _ in range(400):
    n = rng.choice([0, 1, 2, 5, 20, rng.randint(0, 300)])
    arr = sorted(rng.randint(0, rng.choice([3, 20, 1000])) for _ in range(n))
    key = rng.choice(arr) if arr and rng.random() < 0.7 else rng.randint(0, 25)
    lines.append(" ".join(map(str, [key] + arr)))
    expect.append(f"count {bisect.bisect_right(arr, key) - bisect.bisect_left(arr, key)}")
check(run(exe, "\n".join(lines) + "\n").split("\n")[:-1] == expect, "ex6: upper_bound - lower_bound counts the equal elements (400 random sorted arrays)")

# ---- the challenge: radix sort
exe = build("challenge-radix.asm")
lines, expect = [], []
for _ in range(300):
    n = rng.choice([0, 1, 2, 3, 100, 1000, rng.randint(0, 2000)])
    hi = rng.choice([255, 65535, 4294967295, 1000])
    v = [rng.randint(0, hi) for _ in range(n)]
    if rng.random() < 0.2:
        v += [0, 4294967295, 255, 256, 65535, 65536, 16777215, 16777216]
    lines.append(" ".join(map(str, v)))
    expect.append("sorted:" + "".join(f" {x}" for x in sorted(v)))
check(run(exe, "\n".join(lines) + "\n").split("\n")[:-1] == expect, "challenge: radix sort equals sorted() (300 random lines, up to 2000 numbers, values up to 2^32-1, edge values at byte boundaries)")

# ---- the documentation exercise
exe = build("doc-bitops.asm")
check(run(exe).split("\n")[:-1] == ["tzcnt(0) = 64, CF = 1", "bsf(0): ZF = 1, destination still 123",
                                    "bt reg, 70 on the word 0x40: CF = 1", "bt [mem], 70 on {0, 0x40}: CF = 1"],
      "doc: TZCNT(0) = 64 with CF set; BSF(0) sets ZF and leaves the destination alone; BT reg uses the bit number mod 64; BT [mem] reaches the next quadword")

sys.exit(1 if failed else 0)
