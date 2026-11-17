# Chapter 18 in Python: heapq (a binary min-heap kept in a plain list) and bisect (binary search on a sorted list).
# Python's standard library has no tree: a sorted list plus bisect plays the part, at the price of O(n) inserts.
import bisect
import heapq

vals = [9, 4, 7, 1, 8, 2, 6, 3, 5]
h = [(v, i) for i, v in enumerate(vals)]
heapq.heapify(h)                                   # O(n), like pq_load
out = []
while h:
    out.append(heapq.heappop(h)[0])
print("Python heapq pops", out)
print("Python heapq.nlargest(3, ...) =", heapq.nlargest(3, vals), "(the top-K challenge in one call)")

keys = []
for k in [50, 30, 70, 20, 40, 60, 80]:
    bisect.insort(keys, k)
print("Python bisect.insort keeps a sorted list:", keys, "; bisect_left(keys, 60) =", bisect.bisect_left(keys, 60))
