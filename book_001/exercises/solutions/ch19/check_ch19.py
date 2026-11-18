#!/usr/bin/env python3
"""check_ch19.py - build and check every Chapter 19 exercise solution (run from anywhere).
  ex1  ex1-offsets.in / .expected      arena offsets, run through the chapter's ./arena
  ex2  ex2-scratch-loop.asm            arena_mark / arena_release keeps a loop at 150 bytes
  ex3  ex3-slot-sizes.asm              which slot sizes pool_init accepts, and the rounding
  ex4  ex4-growth.asm                  a pool grows: addresses move, handles do not
  ex5  ex5-draw.in / .expected         the pool after a sequence, run through the chapter's ./pool
  ex6  ex6-trim.asm                    ask for the most, trim to what was written
  doc  doc-answers.md                  the quoted manual text and Zig source are still what the answers say
  challenge-sizeclass.asm              two pools behind one kind of handle; 8 random sessions against a model
  debugging/broken, debugging/solutions  19-stale-handle: the broken program shows the bug, the fixed one does not
"""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
LIB = os.path.join(ROOT, "projects", "ose-character-manager", "lib")
CH19 = os.path.join(ROOT, "chapters", "19-allocators")
tmp = tempfile.mkdtemp()
failed = 0


def build(path, name):
    obj, exe = os.path.join(tmp, name + ".o"), os.path.join(tmp, name)
    subprocess.run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-g", "-I", LIB, "-o", obj, path], check=True)
    subprocess.run(["ld", "-o", exe, obj], check=True)
    return exe


def run(exe, text=""):
    return subprocess.run([exe], input=text, capture_output=True, text=True, timeout=20).stdout


def check(ok, what):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    failed += not ok


subprocess.run(["make", "-s", "-C", CH19, "arena", "pool"], check=True, capture_output=True)
arena, pool = os.path.join(CH19, "arena"), os.path.join(CH19, "pool")

# ---- exercise 1
text = open(os.path.join(HERE, "ex1-offsets.in")).read()
out = run(arena, text)
check(out == open(os.path.join(HERE, "ex1-offsets.expected")).read(), "ex1: the arena prints the expected output")
check([l.split()[1] for l in out.split("\n")[:6]] == ["0", "4", "8", "16", "32", "48"] and "used 64 of 4096, peak 64" in out,
      "ex1: offsets 0, 4, 8, 16, 32, 48 (the hand-worked table of ex1-answer.md), 64 bytes of cursor for 33 of data")

# ---- exercise 2
out = run(build(os.path.join(HERE, "ex2-scratch-loop.asm"), "ex2")).split("\n")
check(out[0] == "with mark/release: 1000 iterations, peak 150" and out[1] == "without release: out of memory after 26 iterations",
      "ex2: with a mark per iteration the peak stays 150 for 1000 iterations; without release 4096 bytes last 26 (152 per iteration after the first)")

# ---- exercise 3
out = run(build(os.path.join(HERE, "ex3-slot-sizes.asm"), "ex3")).split("\n")
want = ["size 1 -> refused", "size 2 -> refused", "size 3 -> refused", "size 4 -> slots of 8 bytes", "size 5 -> slots of 8 bytes",
        "size 8 -> slots of 8 bytes", "size 9 -> slots of 16 bytes", "size 16 -> slots of 16 bytes", "size 65536 -> slots of 65536 bytes",
        "size 65537 -> refused"]
check(out[:10] == want, "ex3: slots under 4 bytes are refused (no room for the link), the rest are rounded up to a multiple of 8, 65536 is the maximum")

# ---- exercise 4
out = run(build(os.path.join(HERE, "ex4-growth.asm"), "ex4")).split("\n")
check(out[:4] == ["capacity: 4", "capacity: 8", "slot 0 moved: yes", "handle 0 still reads: 100"],
      "ex4: the fifth allocation doubles the pool; slot 0's address changes, handle 0 still reads 100")

# ---- exercise 5
out = run(pool, open(os.path.join(HERE, "ex5-draw.in")).read())
check(out == open(os.path.join(HERE, "ex5-draw.expected")).read(), "ex5: the pool prints the expected output")
check("slots: [.][.][30][50]" in out and "gens: 2 2 1 3" in out and "free: 0 -> 1 -> end" in out, "ex5: the hand-drawn state of ex5-answer.md")

# ---- exercise 6
out = run(build(os.path.join(HERE, "ex6-trim.asm"), "ex6")).split("\n")
check(out[:3] == ["text: 12345, arena used: 5", "text: 7, arena used: 6", "text: 4000000000, arena used: 16"],
      "ex6: the buffer asked for 10 bytes and was trimmed to the digits written (5, then 1, then 10 more)")

# ---- the independent challenge: 8 random sessions against the model
exe = build(os.path.join(HERE, "challenge-sizeclass.asm"), "sizeclass")
bad = 0
for seed in range(1, 9):
    text = subprocess.run([sys.executable, "-I", os.path.join(HERE, "challenge-sizeclass-fuzz.py"), str(seed), "3000"], capture_output=True, text=True).stdout
    want = subprocess.run([sys.executable, "-I", os.path.join(HERE, "challenge-sizeclass-model.py")], input=text, capture_output=True, text=True).stdout
    got = run(exe, text)
    if got != want:
        bad += 1
        for n, (g, w) in enumerate(zip(got.split("\n"), want.split("\n"))):
            if g != w:
                print(f"  seed {seed}, line {n + 1}: assembly {g!r}, model {w!r}")
                break
check(bad == 0, "challenge: 8 random sessions of 3000 commands equal the model")
out = run(exe, "a 8 111\na 40 333\ng 0 1\ng 2147483648 1\nf 2147483648 1\ng 2147483648 1\ns\n").split("\n")
check(out[:7] == ["handle 0:1", "handle 2147483648:1", "value 111", "value 333", "freed", "stale", "small 1 of 4, large 0 of 4"],
      "challenge: class 1 handles carry the top bit of the index; a freed one is stale")

# ---- the broken program and its solution
for kind, name, want in [("broken", "broken", ["undo 0:1 -> Pip", "undo 1:1 -> stale"]), ("solutions", "fixed", ["undo 0:1 -> stale", "undo 1:1 -> stale"])]:
    d = os.path.join(ROOT, "debugging", kind, "19-stale-handle")
    subprocess.run(["make", "-s", "-C", d], check=True, capture_output=True)
    out = run(os.path.join(d, name)).split("\n")
    subprocess.run(["make", "-s", "-C", d, "clean"], capture_output=True)
    check(out[3:5] == ["buried Pip as 0:1", want[0]] if kind == "broken" else out[3:6] == ["buried Pip as 0:2", want[0], want[1]],
          f"19-stale-handle: the {name} program prints {want[0]!r}")

# ---- the documentation answers still quote what the manual and the Zig source say
doc = open(os.path.join(HERE, "doc-answers.md")).read()
man = subprocess.run("man 2 mmap 2>/dev/null | tr -s ' \\n' ' '", shell=True, capture_output=True, text=True).stdout
if man.strip():
    check("initialized to zero" in man.replace("‐ ", "").replace("- ", "-") or "to zero" in man, "doc 1: man 2 mmap says an anonymous mapping is initialized to zero")
    check("must be a multiple of the page size (but length need not be)" in man.replace("  ", " "), "doc 2: man 2 munmap: addr must be a page multiple, length need not be")
else:
    print("skip  doc 1-2: no man pages on this machine")
zig = subprocess.run(["zig", "env"], capture_output=True, text=True).stdout
std = [l.split('"')[1] for l in zig.split("\n") if ".std_dir" in l]
f = os.path.join(std[0], "heap", "ArenaAllocator.zig") if std else ""
if f and os.path.exists(f):
    src = open(f).read()
    check("retain_capacity" in src and "retain_with_limit" in src and "free_all" in src, "doc 3: Zig's ArenaAllocator.ResetMode has free_all, retain_capacity, retain_with_limit")
else:
    print("skip  doc 3: Zig's standard library is not available")
header = " ".join(l.lstrip("# ").strip() for l in open(os.path.join(LIB, "pool_functions.inc")).read().split("\n"))
check("good until the next pool_alloc" in header, "doc 4: lib/pool_functions.inc says a returned pointer is good until the next pool_alloc")
check("DF = 0" in doc, "doc 5: the answer mentions the direction flag")

shutil.rmtree(tmp, ignore_errors=True)
sys.exit(1 if failed else 0)
