#!/usr/bin/env python3
"""check_ch18.py - build, run and check every solution of Chapter 18 (run from anywhere).
  ex1-answer.md        the two trees and their heights                   checked against draw.py and ./bst
  ex2-depth.asm        the level of a key (w K)                           against an independent Python tree, 12 random sessions
  ex3-answer.md        three deletions, three node tables                 against ./bst
  ex4-maxheap.asm      a MAX-heap: x pops the largest                     against a sorted list, 8 random sessions
  ex5-answer.md        heapify against n pushes, comparison counts        against ./heap
  ex6-answer.md        how deep the recursive walk can go in 64 KiB       found by bisection, three times
  challenge-topk.asm   the K largest of a stream                          against a model, 12 random sessions
  doc-levels.asm       levels of a heap, with BSR                         against int.bit_length()
  the broken and fixed programs of debugging/*/18-heap-one-child          the fixed one sorts, the broken one does not
"""
import os
import random
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
LIB = os.path.join(ROOT, "projects", "ose-character-manager", "lib")
CH = os.path.join(ROOT, "chapters", "18-trees-and-heaps")
tmp = tempfile.mkdtemp()
failed = 0


def build(src, extra=()):
    base = os.path.basename(src)[:-4]
    obj, exe = os.path.join(tmp, base + ".o"), os.path.join(tmp, base)
    subprocess.run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-g", "-I", LIB, "-I", os.path.dirname(src), *extra, "-o", obj, src], check=True)
    subprocess.run(["ld", "-o", exe, obj], check=True)
    return exe


def run(exe, text, timeout=30):
    return subprocess.run([exe], input=text, capture_output=True, text=True, timeout=timeout).stdout


def sh_ch(cmd, text=None):
    return subprocess.run(cmd, shell=True, input=text, capture_output=True, text=True, cwd=CH).stdout


def check(ok, what):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    failed += not ok


subprocess.run(["make", "-s", "-C", CH], check=True, capture_output=True)
read = lambda name: open(os.path.join(HERE, name), encoding="utf-8").read()

# ---- exercise 1
ans = read("ex1-answer.md")
t1 = sh_ch("python3 draw.py bst 50 30 70 20 40 60 80").rstrip("\n")
t2 = sh_ch("python3 draw.py bst 20 30 40 50 60 70 80").rstrip("\n")
h1 = sh_ch("./bst", "i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nh\n").strip()
h2 = sh_ch("./bst", "i 20\ni 30\ni 40\ni 50\ni 60\ni 70\ni 80\nh\n").split("\n")[-2]
check(t1 in ans and t2 in ans and h1.endswith("height 3, 7 nodes") and h2 == "height 7, 7 nodes",
      "ex1: the two drawings in the answer are draw.py's, and ./bst reports height 3 and height 7")

# ---- exercise 2: levels against a Python tree
exe = build(os.path.join(HERE, "ex2-depth.asm"))
bad = 0
for seed in range(1, 13):
    rnd = random.Random(seed)
    keys, cmds, want = [], [], []
    nodes = []                                    # [key, left, right]
    for _ in range(300):
        k = rnd.randint(0, 60)
        if rnd.random() < 0.5:
            cmds.append(f"i {k}")
            nodes.append([k, None, None])
            if len(nodes) > 1:
                cur = 0
                while True:
                    side = 1 if k < nodes[cur][0] else 2
                    if nodes[cur][side] is None:
                        nodes[cur][side] = len(nodes) - 1
                        break
                    cur = nodes[cur][side]
        else:
            cmds.append(f"w {k}")
            cur, level = (0 if nodes else None), 0
            while cur is not None:
                level += 1
                if nodes[cur][0] == k:
                    break
                cur = nodes[cur][1 if k < nodes[cur][0] else 2]
            want.append(f"{k} is at level {level}" if cur is not None else f"{k} is not in the tree")
    got = run(exe, "\n".join(cmds) + "\n").split("\n")[:-1]
    bad += got != want
check(bad == 0, "ex2: w K agrees with an independent Python tree (12 random sessions of 300 commands)")

# ---- exercise 3
ans = read("ex3-answer.md")
out = sh_ch("./bst", "i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nd 20\nv\nd 30\nv\nd 50\nv\n").split("\n")
tabs, cur = [], []
for line in out:
    if line.startswith("root"):
        if cur:
            tabs.append("\n".join(cur))
        cur = [line]
    elif line.startswith("  "):
        cur.append(line)
tabs.append("\n".join(cur))
check(len(tabs) == 3 and all(t in ans for t in tabs), "ex3: the three node tables in the answer are what ./bst prints")

# ---- exercise 4: the max-heap against a sorted list
exe = build(os.path.join(HERE, "ex4-maxheap.asm"))
bad = 0
for seed in range(1, 9):
    rnd = random.Random(seed)
    cmds, want, items = [], [], []
    for _ in range(1500):
        r = rnd.random()
        if r < 0.5:
            p, v = rnd.choice([rnd.randint(0, 9), rnd.randint(0, 99999)]), rnd.randint(0, 20)
            cmds.append(f"e {p} {v}")
            want.append(f"pushed {p}:{v}")
            items.append((p, v))
        elif r < 0.85:
            cmds.append("x")
            if items:
                m = max(items)
                items.remove(m)
                want.append(f"popped {m[0]}:{m[1]}")
            else:
                want.append("empty")
        else:
            cmds.append("k")
            want.append(f"largest {max(items)[0]}:{max(items)[1]}" if items else "empty")
    bad += run(exe, "\n".join(cmds) + "\n").split("\n")[:-1] != want
check(bad == 0, "ex4: the max-heap pops the largest (priority, payload) every time (8 random sessions of 1500 commands)")

# ---- exercise 5
ans = read("ex5-answer.md")
n = 64
asc = list(range(1, n + 1))
shuf = asc[:]
random.Random(5).shuffle(shuf)
ok = True
for name, vals in (("ascending 1..64", asc), ("descending 64..1", asc[::-1]), ("shuffled (seed 5)", shuf)):
    o = sh_ch("./heap", "b " + " ".join(map(str, vals)) + "\nB " + " ".join(map(str, vals)) + "\n").split("\n")
    ok &= f"| {name} | {o[0].split()[-2]} | {o[1].split()[-2]} |" in ans
check(ok, "ex5: every number in the table is what ./heap counts")

# ---- exercise 6
def survives(n):
    data = "".join(f"i {k}\n" for k in range(1, n + 1)) + "r\n"
    return subprocess.run(["sh", "-c", "ulimit -s 64; exec env -i ./bst"], input=data, capture_output=True, text=True, cwd=CH).returncode == 0


found = []
for _ in range(3):
    lo, hi = 1000, 2100
    while lo < hi:
        mid = (lo + hi + 1) // 2
        if survives(mid):
            lo = mid
        else:
            hi = mid - 1
    found.append(lo)
data = "".join(f"i {k}\n" for k in range(1, 3001)) + "p\n"
p_ok = subprocess.run(["sh", "-c", "ulimit -s 64; exec env -i ./bst"], input=data, capture_output=True, text=True, cwd=CH)
check(all(1800 <= f <= 2047 for f in found) and not survives(2100) and p_ok.returncode == 0 and p_ok.stdout.rstrip().endswith("3000"),
      f"ex6: the recursive walk survives about {found} levels in 64 KiB (limit 2048), the explicit-stack walk (p) does 3000")

# ---- the challenge
exe = build(os.path.join(HERE, "challenge-topk.asm"))
bad = 0
for seed in range(1, 13):
    text = subprocess.run([sys.executable, "-I", os.path.join(HERE, "challenge-topk-fuzz.py"), str(seed), "1500"], capture_output=True, text=True).stdout
    want = subprocess.run([sys.executable, "-I", os.path.join(HERE, "challenge-topk-model.py")], input=text, capture_output=True, text=True).stdout
    bad += run(exe, text) != want
check(bad == 0, "challenge: top-K equals the model on 12 random sessions of 1500 commands")

# ---- the documentation exercise
exe = build(os.path.join(HERE, "doc-levels.asm"))
nums = [0, 1, 2, 3, 4, 7, 8, 15, 16, 1000, 1023, 1024, 65535, 65536, 4294967295]
got = run(exe, "".join(f"{x}\n" for x in nums)).split("\n")[:-1]
check(got == [f"{x} elements: {x.bit_length()} levels" for x in nums], "doc: bsr gives int.bit_length() for 0, powers of two, and their neighbours")

# ---- the broken program and its fix
dbg = os.path.join(ROOT, "debugging")
seq = "".join(f"e {x}\n" for x in (9, 4, 7, 1, 8, 2, 6, 3, 5)) + "x\n" * 9
popped = lambda exe: [l for l in run(exe, seq).split("\n") if l.startswith("popped")]
bad_exe = build(os.path.join(dbg, "broken", "18-heap-one-child", "broken.asm"))
fixed_exe = build(os.path.join(dbg, "solutions", "18-heap-one-child", "fixed.asm"))
check(popped(fixed_exe) == [f"popped {k}" for k in range(1, 10)], "broken program: the fixed version pops 1 .. 9 in order")
check(popped(bad_exe) != [f"popped {k}" for k in range(1, 10)] and popped(bad_exe)[:2] == ["popped 1", "popped 3"], "broken program: the broken version pops 1, 3, ...  (it is broken)")

print("FAIL" if failed else "all pass")
sys.exit(1 if failed else 0)
