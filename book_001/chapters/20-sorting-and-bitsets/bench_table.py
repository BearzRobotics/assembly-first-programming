#!/usr/bin/env python3
"""bench_table.py - print the comparison counts of every sortbench program as a table (the times are not shown: they vary)."""
import re
import subprocess

ROWS = [("insertion sort", "ins"), ("naive quicksort (first pivot)", "naive"), ("quicksort (median of three)", "quick"),
        ("the same, through a callback", "cb"), ("merge sort of indexes", "merge"), ("counting sort of bytes", "count")]
COLS = ["random", "sorted", "reversed", "equal"]
print(f"{'comparisons, n = 2000':<32}" + "".join(f"{c:>10}" for c in COLS))
for label, key in ROWS:
    cells = []
    for c in COLS:
        out = subprocess.run([f"./bench_{key}_{c}"], capture_output=True, text=True, timeout=120).stdout
        cells.append(int(re.search(r"compares (\d+)", out).group(1)))
    print(f"{label:<32}" + "".join(f"{v:>10}" for v in cells))
