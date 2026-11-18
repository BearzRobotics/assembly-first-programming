#!/usr/bin/env python3
"""check_bench.py - every comparison count printed by the sortbench programs must equal the model's.

The programs are built by `make` (bench_ALGORITHM_DATA); the data is the same linear congruential generator as Chapter 16's, so
the model can rebuild it. Only the comparison counts are checked: the times vary from run to run.   Run from this directory.
"""
import re
import subprocess
import sys

import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import model_sorts as m

N = 2000
M = 0xFFFFFFFF


def data(kind):
    if kind == "random":
        r, out = 12345, []
        for _ in range(N):
            r = (r * 1664525 + 1013904223) & M
            out.append(r >> 8)
        return out
    if kind == "sorted":
        return list(range(N))
    if kind == "reversed":
        return [N - i for i in range(N)]
    return [7] * N


def expected(algo, kind):
    a = data(kind)
    if algo == "ins":
        return m.insertion(a, 0, N - 1)
    if algo == "naive":
        return m.naive(a, 0, N - 1)
    if algo in ("quick", "cb"):
        return m.quick(a, 0, N - 1)
    if algo == "merge":
        return m.merge_argsort(a)[1]
    return 0


bad = 0
for algo in ("ins", "naive", "quick", "cb", "merge", "count"):
    for kind in ("random", "sorted", "reversed", "equal"):
        out = subprocess.run([f"./bench_{algo}_{kind}"], capture_output=True, text=True, timeout=120).stdout
        got = int(re.search(r"compares (\d+)", out).group(1))
        want = expected(algo, kind)
        if got != want:
            print(f"FAIL  bench_{algo}_{kind}: compares {got}, the model says {want}")
            bad += 1
print("pass  all 24 sortbench comparison counts equal the model's (n = 2000)" if not bad else "FAIL")
# the claims the chapter makes about shapes
sorted_n = N * (N - 1) // 2
out = lambda p: int(re.search(r"compares (\d+)", subprocess.run([p], capture_output=True, text=True).stdout).group(1))
claims = [
    ("naive quicksort on sorted input makes n(n-1)/2 comparisons", out("./bench_naive_sorted") == sorted_n),
    ("naive quicksort on equal elements makes n(n-1)/2 comparisons", out("./bench_naive_equal") == sorted_n),
    ("insertion sort on sorted input makes n-1 comparisons", out("./bench_ins_sorted") == N - 1),
    ("the callback quicksort makes exactly the comparisons of the library quicksort", all(out(f"./bench_cb_{k}") == out(f"./bench_quick_{k}") for k in ("random", "sorted", "reversed", "equal"))),
    ("median-of-three quicksort stays far below n(n-1)/2 on sorted input", out("./bench_quick_sorted") < sorted_n // 50),
]
for text, ok in claims:
    print(("pass  " if ok else "FAIL  ") + text)
    bad += not ok
sys.exit(1 if bad else 0)
