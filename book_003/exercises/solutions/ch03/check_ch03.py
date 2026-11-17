#!/usr/bin/env python3
"""Re-derives every answer of Chapter 3's exercises. Needs Zig 0.17.1, gcc, strace, objdump.  Usage: python3 -I check_ch03.py"""
import os, subprocess, sys, tempfile, re
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "03-zig-for-systems-programming")
failed = 0
tmp = tempfile.mkdtemp(prefix="ch03.")

def check(name, ok, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + name + ((": " + detail) if detail and not ok else ""))
    failed += not ok

def run(cmd, **kw):
    kw.setdefault("cwd", tmp)
    return subprocess.run(cmd, capture_output=True, text=True, timeout=600, **kw)

def build(src, *extra, name=None):
    exe = os.path.join(tmp, name or os.path.splitext(src)[0])
    r = run(["zig", "build-exe", os.path.join(HERE, src), "-femit-bin=" + exe, "--cache-dir", os.path.join(tmp, "c")] + list(extra))
    if r.returncode: print(r.stderr); sys.exit("build failed: " + src)
    return exe

r = run([build("ex1_layout.zig")])
check("ex1: struct 8 (reordered), extern 12 with offsets 0 2 4 8, packed 8 bytes, Q 1 byte",
      r.stdout == "struct        size  8\nextern struct size 12, offsets 0 2 4 8\npacked struct size  8 (64 bits)\nQ: 8 bits in 1 byte(s)\n", r.stdout + r.stderr)
total = sum(len(f"string number {i}") for i in range(1000))
r = run([build("ex2_arena.zig")])
check("ex2: 1000 strings in one arena, no leaks", r.stdout == f"1000 strings, {total} bytes of text, leaks: ok\n", r.stdout + r.stderr)
r = run(["zig", "test", os.path.join(HERE, "ex3_errors.zig"), "--cache-dir", os.path.join(tmp, "c")])
check("ex3: parseHex and errdefer: All 3 tests passed", "All 3 tests passed." in r.stderr + r.stdout, r.stderr[-300:])
r = run([build("ex4_comptime.zig")])
check("ex4: table at compile time, Matrix 6 bytes, transpose",
      r.stdout == "squares[0..5] = 0 1 4 9 16\nMatrix(u8, 2, 3) is 6 bytes; transposed: [1 4] [2 5] [3 6]\n", r.stdout + r.stderr)
obj = os.path.join(tmp, "ex5_cabi.o")
r = run(["zig", "build-obj", os.path.join(HERE, "ex5_cabi.zig"), "-femit-bin=" + obj, "--cache-dir", os.path.join(tmp, "c")])
r2 = run(["gcc", os.path.join(HERE, "ex5_user.c"), obj, "-o", os.path.join(tmp, "ex5")])
r3 = run([os.path.join(tmp, "ex5")])
check("ex5: a C program calls a Zig function through the C ABI", r3.stdout == "zig_max(3, 9) = 9, zig_max(-4, -7) = -4\n", r.stderr + r2.stderr + r3.stdout)
# ex6: an old glibc target cannot link a newer function
r = run(["zig", "build-exe", os.path.join(CH, "src", "glibcver_new.zig"), "-target", "x86_64-linux-gnu.2.17", "-lc", "-femit-bin=" + os.path.join(tmp, "bad"), "--cache-dir", os.path.join(tmp, "c")])
check("ex6: glibc 2.17 has no getrandom (link error names it)", r.returncode != 0 and "undefined symbol: getrandom" in r.stderr, r.stderr[:200])
r = run(["zig", "build-exe", os.path.join(CH, "src", "glibcver_new.zig"), "-target", "x86_64-linux-gnu", "-lc", "-femit-bin=" + os.path.join(tmp, "new"), "--cache-dir", os.path.join(tmp, "c")])
d = run(["objdump", "-T", os.path.join(tmp, "new")]).stdout
check("ex6: against the default glibc it links and records GLIBC_2.25", r.returncode == 0 and "GLIBC_2.25" in d)
# challenge
r = run(["zig", "test", os.path.join(HERE, "challenge_ring_tests.zig"), "--cache-dir", os.path.join(tmp, "c")], cwd=HERE)
check("challenge: Ring(T, N) passes the checker's four tests", "All 4 tests passed." in r.stderr + r.stdout, r.stderr[-300:])
# doc: the page allocator maps whole pages with mmap
lib = re.search(r'\.lib_dir = "([^"]+)"', run(["zig", "env"]).stdout).group(1)
src = open(os.path.join(lib, "std", "heap", "PageAllocator.zig")).read()
exe = build("doc_pagealloc.zig")
calls = run([os.path.join(CH, "..", "01-what-is-systems-programming", "trace.sh"), "calls", "mmap", exe]).stdout.splitlines()
check("doc: PageAllocator.zig uses mmap, and 100 bytes became a 4096-byte mapping", "mmap" in src and "4096," in calls[-1], calls[-1] if calls else "no calls")
sys.exit(1 if failed else 0)
