# Chapter 20 in Python: sorted() (Timsort, stable), bisect (lower_bound / upper_bound), and a bitset kept in an int.
# Counting comparisons needs a comparison FUNCTION (functools.cmp_to_key); the ordinary key= form never calls one.
import bisect
from functools import cmp_to_key

N = 2000
M = 0xFFFFFFFF


def data(kind):
    if kind == "random":
        r, out = 12345, []
        for _ in range(N):
            r = (r * 1664525 + 1013904223) & M
            out.append(r >> 8)
        return out
    return {"sorted": list(range(N)), "reversed": [N - i for i in range(N)], "equal": [7] * N}[kind]


def comparisons(kind):
    count = 0

    def cmp(a, b):
        nonlocal count
        count += 1
        return (a > b) - (a < b)

    sorted(data(kind), key=cmp_to_key(cmp))
    return count


items = [(i % 3, i) for i in range(30)]
by_key = sorted(items, key=lambda t: t[0])
stable = all(a[1] < b[1] for a, b in zip(by_key, by_key[1:]) if a[0] == b[0])
print("Python  sorted (Timsort)      random %d  sorted %d  reversed %d  equal %d  stable: %s"
      % (comparisons("random"), comparisons("sorted"), comparisons("reversed"), comparisons("equal"), "yes" if stable else "no"))
s = sorted(data("random"))
key = 5000000
print("Python  bisect_left(%d) = %d, bisect_right = %d" % (key, bisect.bisect_left(s, key), bisect.bisect_right(s, key)))
marks = 0
for i in (2, 5, 64, 69):
    marks |= 1 << i
rest = marks >> 6 << 6
print("Python  marks {2,5,64,69}: count %d, first set bit at or after 6: %d" % (marks.bit_count(), (rest & -rest).bit_length() - 1))
