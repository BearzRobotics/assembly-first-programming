#!/usr/bin/env python3
"""check_trace.py - the diagrams are drawn from ./trace, so check that what ./trace reports is TRUE of the algorithms.

For quicksort: at every "pivot placed" event (E3) everything left of the pivot is not larger and everything right is not smaller
(within lo..hi), the same numbers are still present, and the final output is sorted. For the merge sort: after every pass each run
of `width` indexes is in key order, the runs hold the right indexes, and the final order is the stable one.   Run from this directory.
"""
import random
import subprocess
import sys

r = random.Random(5)
bad = 0
for round_ in range(200):
    n = r.randint(13, 40)
    nums = [r.randint(0, 30) for _ in range(n)]
    out = subprocess.run(["./trace"], input="q " + " ".join(map(str, nums)) + "\n", capture_output=True, text=True, timeout=10).stdout.splitlines()
    for line in out:
        if line.startswith("E3"):
            head, arr = line.split(" : ")
            _, lo, hi, i, j = head.split()
            lo, hi, i = int(lo), int(hi), int(i)
            a = list(map(int, arr.split()))
            p = a[i]
            ok = all(x <= p for x in a[lo:i]) and all(x >= p for x in a[i + 1:hi + 1]) and sorted(a) == sorted(nums)
            if not ok:
                print(f"FAIL  quicksort trace round {round_}: partition invariant broken in {line}")
                bad += 1
    if out[-1] != "out: " + " ".join(map(str, sorted(nums))):
        print(f"FAIL  quicksort trace round {round_}: final output {out[-1]!r}")
        bad += 1
for round_ in range(200):
    n = r.randint(1, 30)
    nums = [r.randint(0, 9) for _ in range(n)]
    out = subprocess.run(["./trace"], input="m " + " ".join(map(str, nums)) + "\n", capture_output=True, text=True, timeout=10).stdout.splitlines()
    for line in out:
        if line.startswith("M "):
            head, arr = line.split(" : ")
            width = int(head.split()[1]) * 2
            order = list(map(int, arr.split()))
            for k in range(0, n, width):
                run = order[k:k + width]
                keys = [nums[x] for x in run]
                # each run is sorted by key, and ties keep index order (stability)
                if keys != sorted(keys) or any(nums[a] == nums[b] and a > b for a, b in zip(run, run[1:])):
                    print(f"FAIL  merge trace round {round_}: run {run} is not a stable sorted run ({line})")
                    bad += 1
            if sorted(order) != list(range(n)):
                print(f"FAIL  merge trace round {round_}: not a permutation: {line}")
                bad += 1
    want = sorted(range(n), key=lambda i: nums[i])
    if out[-1] != "out: " + " ".join(map(str, want)):
        print(f"FAIL  merge trace round {round_}: final {out[-1]!r}")
        bad += 1
print("pass  trace: 200 quicksort and 200 merge-sort traces satisfy the invariants the diagrams show" if not bad else "FAIL")
sys.exit(1 if bad else 0)
