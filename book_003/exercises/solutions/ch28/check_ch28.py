#!/usr/bin/env python3
"""check_ch28.py - build and run the Chapter 28 solutions. Timing checks use generous ratios (min of several repetitions) so that
a loaded machine does not make them flaky; every exact number checked here is a count or a size, never a time."""
import bisect
import collections
import math
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "28-performance-and-data-oriented-design"))
BENCH = os.path.join(CH, "src", "bench.zig")
failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:700])


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=900, **kw)


subprocess.run(["zig", "build"], cwd=CH, check=True, capture_output=True)
work = tempfile.mkdtemp(prefix="ch28-")


def build(name, bench=True):
    exe = os.path.join(work, name)
    mods = f"--dep bench -Mroot={HERE}/{name}.zig -Mbench={BENCH}" if bench else f"-Mroot={HERE}/{name}.zig"
    p = sh(f"zig build-exe -O ReleaseFast {mods} -femit-bin={exe} --cache-dir {work}/cache", cwd=work)
    if p.returncode != 0:
        check(False, f"{name} builds", p.stderr)
    return exe


def last_true(out, text):
    return any(text in l and l.rstrip().endswith("true") for l in out.splitlines())


# ex1
p = sh(build("ex1_bench"))
check(all(last_true(p.stdout, t) for t in ["the output is sorted", "sorting costs more than copying", "min <= median <= max"]), "ex1: honest benchmark: sorted output, sort costs more than copy, min <= median <= max", p.stdout + p.stderr)

# ex2: sizes and lines are exact
p = sh(build("ex2_layout"))
check("@sizeOf(Record) = 48" in p.stdout and "AoS streams 192000000 bytes = 3000000 cache lines; SoA streams 32000000 bytes = 500000 cache lines" in p.stdout, "ex2: Record is 48 bytes; summing one field streams 6x fewer bytes with a struct of arrays", p.stdout)
check(last_true(p.stdout, "SoA is at least 1.5x faster"), "ex2: and the struct of arrays is measurably faster", p.stdout)

# ex3
p = sh(build("ex3_hotcold"))
check("@sizeOf(Entity) = 256, @sizeOf(Hot) = 16" in p.stdout and "(16x fewer)" in p.stdout, "ex3: 256-byte entity, 16-byte hot part: 16x fewer bytes per step", p.stdout)
check(last_true(p.stdout, "at least 2x faster"), "ex3: the split version is at least 2x faster", p.stdout)


# ex4 / ex5: counts of system calls from strace
def trace_calls(exe, args, pattern_begin=None):
    t = os.path.join(work, "trace")
    sh(f"strace -f -qq -e trace=mmap,munmap,brk,mremap,write,writev -o {t} {exe} {args} >/dev/null 2>&1")
    return open(t).read().split("\n")


exe4 = build("ex4_arena", bench=False)
counts = {}
for which in ["page", "arena", "fixed"]:
    on, n = False, 0
    for l in trace_calls(exe4, which):
        if re.search(r'write\(2, "BEGIN\\n"', l):
            on = True
        elif re.search(r'write\(2, "END\\n"', l):
            on = False
        elif on and re.search(r"\b(mmap|mremap)\(", l):
            n += 1
    counts[which] = n
check(counts["page"] == 10000 and counts["arena"] < 30 and counts["fixed"] == 0, "ex4: 10,000 allocations cost 10,000 mmaps with page_allocator, a handful with an arena, none with a fixed buffer", counts)

exe5 = build("ex5_batch", bench=False)
ok5 = True
detail = {}
for size in [1, 10, 100, 1000, 4096, 65536]:
    lines = trace_calls(exe5, str(size))
    n = sum(1 for l in lines if re.search(r"\bwrite\(3,", l))
    want = 100000 if size < 10 else math.ceil(100000 / (size // 10))
    detail[size] = (n, want)
    ok5 = ok5 and n == want
check(ok5, "ex5: write calls = ceil(100000 / (size // 10)) for every buffer size (1 -> 100000 ... 65536 -> 16)", detail)

# ex6: the dominant function from the samples
exe6 = build("ex6_mystery", bench=False)
raw = sh(exe6).stdout.split()
nm = sh(f"nm -n --defined-only {exe6}").stdout.splitlines()
syms = []
for l in nm:
    parts = l.split()
    if len(parts) == 3 and parts[1] in "tTwW":
        syms.append((int(parts[0], 16), parts[2]))
starts = [s[0] for s in syms]
cnt = collections.Counter()
for a in raw:
    i = bisect.bisect_right(starts, int(a, 16)) - 1
    cnt[syms[i][1]] += 1
tot = sum(cnt.values())
top = cnt.most_common(1)[0][0]
check(tot > 100 and top.endswith("transform") and cnt[top] / tot > 0.5, "ex6: the sampler names `transform` as the hot function (more than half of the samples)", (tot, cnt.most_common(3)))

# challenge: same answer, much faster
rng = random.Random(7)
vocab = ["w%04d" % i for i in range(1000)]
weights = [1.0 / (i + 1) for i in range(1000)]
words = rng.choices(vocab, weights=weights, k=300000)
text = os.path.join(work, "words.txt")
open(text, "w").write("\n".join(words) + "\n")
slow = build("challenge_slow", bench=False)
fast = build("challenge_fast", bench=False)
import time


def timed(exe):
    best, out = 1e9, ""
    for _ in range(3):
        t0 = time.perf_counter()
        out = subprocess.run([exe, text], capture_output=True, text=True, timeout=600).stdout
        best = min(best, time.perf_counter() - t0)
    return best, out


ts, os_ = timed(slow)
tf, of = timed(fast)
want = collections.Counter(words)
top5 = sorted(want.items(), key=lambda kv: (-kv[1], kv[0]))[:5]
expected_out = f"{len(want)} distinct words\n" + "".join(f"{w} {c}\n" for w, c in top5)
check(os_ == expected_out and of == expected_out, "challenge: both versions print the right counts (checked against Python's Counter)", (os_, of))
check(ts / tf >= 3, "challenge: the fast version is at least 3x faster than the baseline", (ts, tf))

# documentation exercise
p = sh(build("doc_clock", bench=False))
res = {l.split(":")[0]: int(re.search(r"resolution (\d+) ns", l).group(1)) for l in p.stdout.splitlines() if "resolution" in l}
check(res.get("CLOCK_MONOTONIC", 10**9) <= 1000 and "never went backwards in 1,000,000 reads: true" in p.stdout, "doc: CLOCK_MONOTONIC resolution <= 1 us and it never goes backwards", p.stdout)
man = sh("man 2 clock_gettime 2>/dev/null | col -b").stdout
if "CLOCK_MONOTONIC_RAW" in man:
    check("frequency adjustments" in man, "doc: the man page says CLOCK_MONOTONIC is affected by frequency adjustments")
else:
    print("skip  doc: man 2 clock_gettime is not installed")

shutil.rmtree(work, ignore_errors=True)
print("pass" if not failed else f"{failed} FAILED")
sys.exit(1 if failed else 0)
