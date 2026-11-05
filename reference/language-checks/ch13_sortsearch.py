# Chapter 13: Python's sort and bisect, with the comparisons counted.
from functools import cmp_to_key
from bisect import bisect_left
small, x = [], 12345
for _ in range(1000):
    x = (x * 1664525 + 1013904223) & 0xFFFFFFFF
    small.append(x >> 16)
calls = 0
def cmp(a, b):
    global calls
    calls += 1
    return (a > b) - (a < b)
small.sort(key=cmp_to_key(cmp))
print(f"Python sort 1000 pseudo-random numbers: {calls} comparisons (sorted: {small == sorted(small)})")
big = list(range(0, 2_000_000, 2))
for t in (1_999_998, 7):
    calls = 0
    def key(v):
        global calls
        calls += 1
        return v
    i = bisect_left(big, t, key=key)
    print(f"Python bisect_left for {t} in 1000000: index {i}, present: {i < len(big) and big[i] == t}, {calls} key calls")
