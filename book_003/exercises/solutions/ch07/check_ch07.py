#!/usr/bin/env python3
"""check_ch07.py - re-derive the Chapter 7 solutions (run `make` in book_003/chapters/07-memory-allocators first)."""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "07-memory-allocators")
LIB = os.path.join(CH, "src", "lib.zig")
TOOL = os.path.join(CH, "zig-out", "bin", "alloctool")
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, **k):
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=600, **k)
    return r.returncode, r.stdout + r.stderr


def zrun(name):
    return run("zig", "run", "--dep", "alloclib", f"-Mroot={os.path.join(HERE, name)}", f"-Malloclib={LIB}", cwd=CH)


rc, out = run(TOOL, "layout")
check(rc == 0 and "+0128     48 bytes  free\n  +0176     32 bytes  used\n  +0208    224 bytes  free" in out, "ex1: 48-byte front gap, 32-byte block, 224 free")
ans = open(os.path.join(HERE, "ex1-answer.md")).read()
check("+192" in ans and "+176" in ans and "48 bytes" in ans and "224 bytes" in ans, "ex1: the answer file states the arithmetic")

rc, out = zrun("ex2-grow.zig")
check(rc == 0 and out.splitlines() == [
    "grow 100 -> 400 with a free neighbour: true",
    "grow 400 -> 600 with a used neighbour: false",
    "shrink 400 -> 50 always works: true",
    "and the tail became a free block, so growing back to 400: true"], "ex2: grow with a free neighbour only")

nums = {}
for p in ("first", "best"):
    rc, out = run(TOOL, "frag", p)
    m = re.search(r"free (\d+) blocks.*largest free block (\d+)", out)
    f = re.search(r"still fit: (\d+)", out)
    nums[p] = (int(m.group(1)), int(m.group(2)), int(f.group(1)))
check(nums == {"first": (59, 6944, 30), "best": (42, 24208, 47)}, "ex3: first fit 59/6944/30, best fit 42/24208/47")
ans = open(os.path.join(HERE, "ex3-answer.md")).read()
check(all(t in ans for t in ("| 59 | 6944 | 30 |", "| 42 | 24208 | 47 |")), "ex3: the answer file has the same table")

rc, out = zrun("ex4-doublefree.zig")
check(rc == 0 and out.splitlines() == [
    "first destroy: ok", "second destroy: DoubleFree", "destroy of a stack buffer: NotMine",
    "destroy of a pointer into the middle of a slot: NotMine"], "ex4: double free and foreign pointers are refused")

rc, out = zrun("ex5-std.zig")
check(rc == 0 and out.count(": ok, 4026 allocs, 3963 frees, 2011 resize calls") == 4 and "DebugAllocator leak check: ok" in out,
      "ex5: four standard allocators pass the torture test, DebugAllocator reports no leaks")

rc, out = zrun("challenge-sizeclass.zig")
check(rc == 0 and out.splitlines() == [
    "size classes: torture ok (8019 allocs, 7957 frees)", "served by pools: 4507, by the free list: 3512", "pool slots still live: 0"],
      "challenge: the size-class allocator passes the torture test")

rc, out = zrun("doc-resize-remap.zig")
check(rc == 0 and out.splitlines() == [
    "resize 100 -> 4096 (same page): true", "remap 4096 -> 1 MiB succeeded: true; first byte kept: true",
    "a page allocation of 1 MiB has address aligned to 4096: true"], "doc: resize stays in place, remap succeeds and keeps the data")

# the controls: every broken allocator must be rejected, the correct ones must not
for bug, err in (("overlap", "BadBlockSize"), ("no_coalesce", "UncoalescedNeighbours"), ("stale_prev", "BadPrevSize")):
    rc, out = run(TOOL, "torture", "first", bug)
    check(rc == 1 and f"REJECTED ({err})" in out, f"control: the {bug} fault is rejected ({err})")
rc, out = run(TOOL, "torture", "first", "overlap", "nohook")
check(rc != 0, "control: without the invariant hook the overlap fault aborts the program (non-zero exit status)")
for p in ("first", "best"):
    rc, out = run(TOOL, "torture", p)
    check(rc == 0 and "ok" in out, f"control: the correct {p}-fit allocator passes")

print("ch07: %d failed" % bad if bad else "ch07: all checks passed")
sys.exit(1 if bad else 0)
