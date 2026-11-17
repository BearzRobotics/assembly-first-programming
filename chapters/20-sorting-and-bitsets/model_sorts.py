#!/usr/bin/env python3
"""model_sorts.py - an independent model of sorts.asm: the same commands, the same output, the same comparison counts.

The counts are part of the contract: they follow from the algorithm (which element is compared with which), so a
model that reproduces them has the same algorithm, not just the same sorted result.   usage: model_sorts.py < commands
"""
import sys

sys.setrecursionlimit(20000)
NUMS = []
CUTOFF = 12


def insertion(a, lo, hi):
    """Insertion sort of a[lo..hi]; returns the comparisons."""
    cmp = 0
    for i in range(lo + 1, hi + 1):
        key = a[i]
        j = i
        while j > lo:
            cmp += 1
            if a[j - 1] <= key:
                break
            a[j] = a[j - 1]
            j -= 1
        a[j] = key
    return cmp


def quick(a, lo, hi):
    """Median-of-three quicksort with an insertion-sort cutoff: the same comparisons as quick_u32."""
    cmp = 0
    while hi - lo + 1 > CUTOFF:
        mid = (lo + hi) >> 1
        cmp += 1
        if a[mid] < a[lo]:
            a[mid], a[lo] = a[lo], a[mid]
        cmp += 1
        if a[hi] < a[lo]:
            a[hi], a[lo] = a[lo], a[hi]
        cmp += 1
        if a[hi] < a[mid]:
            a[hi], a[mid] = a[mid], a[hi]
        a[mid], a[hi - 1] = a[hi - 1], a[mid]
        p = a[hi - 1]
        i, j = lo, hi - 1
        while True:
            while True:
                i += 1
                cmp += 1
                if not a[i] < p:
                    break
            while True:
                j -= 1
                cmp += 1
                if not p < a[j]:
                    break
            if i >= j:
                break
            a[i], a[j] = a[j], a[i]
        a[i], a[hi - 1] = a[hi - 1], a[i]
        if i - lo <= hi - i:
            cmp += quick(a, lo, i - 1)
            lo = i + 1
        else:
            cmp += quick(a, i + 1, hi)
            hi = i - 1
    if hi - lo + 1 >= 2:
        cmp += insertion(a, lo, hi)
    return cmp


def naive(a, lo, hi):
    if lo >= hi:
        return 0
    p = a[lo]
    i = lo
    cmp = 0
    for j in range(lo + 1, hi + 1):
        cmp += 1
        if a[j] < p:
            i += 1
            a[i], a[j] = a[j], a[i]
    a[lo], a[i] = a[i], a[lo]
    return cmp + naive(a, lo, i - 1) + naive(a, i + 1, hi)


def merge_argsort(keys):
    """Bottom-up merge sort of the indexes 0..n-1 by keys; returns (order, comparisons). Stable."""
    n = len(keys)
    src = list(range(n))
    cmp = 0
    width = 1
    while width < n:
        dst = [0] * n
        for lo in range(0, n, 2 * width):
            mid = min(lo + width, n)
            hi = min(mid + width, n)
            l, r, k = lo, mid, lo
            while l < mid and r < hi:
                cmp += 1
                if keys[src[l]] > keys[src[r]]:
                    dst[k] = src[r]
                    r += 1
                else:
                    dst[k] = src[l]
                    l += 1
                k += 1
            while l < mid:
                dst[k] = src[l]; l += 1; k += 1
            while r < hi:
                dst[k] = src[r]; r += 1; k += 1
        src = dst
        width *= 2
    return src, cmp


def bound(a, key, upper):
    lo, hi, probes = 0, len(a), 0
    while lo < hi:
        mid = (lo + hi) >> 1
        probes += 1
        if (a[mid] <= key) if upper else (a[mid] < key):
            lo = mid + 1
        else:
            hi = mid
    return lo, probes


def show(label, values, cmp):
    assert label != 'sorted:' or values == sorted(NUMS), 'the model itself must sort correctly'
    print(label + "".join(f" {v}" for v in values))
    print(f"compares: {cmp}")


def main():
    global NUMS
    for line in sys.stdin.read().splitlines():
        if not line:
            continue
        cmd, rest = line[0], line[1:]
        try:
            nums = [int(t) for t in rest.split(" ") if t != ""]
            if any(not t.isdigit() for t in rest.split(" ") if t != "") or any(v > 4294967295 for v in nums):
                raise ValueError
        except ValueError:
            print("bad number")
            continue
        if len(nums) > 4096:
            print("too many numbers")
            continue
        a = list(nums)
        NUMS = nums
        if cmd == "i":
            c = insertion(a, 0, len(a) - 1); show("sorted:", a, c)
        elif cmd == "q":
            c = quick(a, 0, len(a) - 1); show("sorted:", a, c)
        elif cmd == "k":
            c = quick(a, 0, len(a) - 1); show("sorted:", a, c)
        elif cmd == "n":
            c = naive(a, 0, len(a) - 1); show("sorted:", a, c)
        elif cmd == "m":
            order, c = merge_argsort(nums)
            assert order == sorted(range(len(nums)), key=lambda i: nums[i]), 'merge sort must be stable'
            show("order:", order, c)
        elif cmd == "c":
            if any(v > 255 for v in nums):
                print("a number above 255")
            else:
                order = sorted(range(len(nums)), key=lambda i: nums[i]); show("order:", order, 0)
        elif cmd == "h":
            if any(v > 255 for v in nums):
                print("a number above 255")
            else:
                show("sorted:", sorted(nums), 0)
        elif cmd == "l":
            if nums:
                key, arr = nums[0], nums[1:]
                lo, p1 = bound(arr, key, False)
                up, p2 = bound(arr, key, True)
                print(f"lower: {lo} (probes {p1})")
                print(f"upper: {up} (probes {p2})")
        else:
            print("unknown command")


if __name__ == "__main__":
    main()
