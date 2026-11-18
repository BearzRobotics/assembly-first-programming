# model.py - an independent model of algos.asm, written from the algorithms' definitions (not from the assembly).
# It must print exactly what ./algos prints. If the two disagree, one of them has a bug.
N_BIG, N_SMALL = 1_000_000, 1000
big = [2 * i for i in range(N_BIG)]


def linear(a, t):
    for i, v in enumerate(a):
        if v == t:
            return i, i + 1
    return -1, len(a)


def binary(a, t):
    lo, hi, n = 0, len(a), 0
    while lo < hi:
        mid = lo + (hi - lo) // 2
        n += 1
        if a[mid] == t:
            return mid, n
        if a[mid] < t:
            lo = mid + 1
        else:
            hi = mid
    return -1, n


def line(label, r):
    idx, n = r
    return f"{label}{'not found' if idx < 0 else f'found at index {idx}'}, {n} comparisons"


def insertion(a):
    n = 0
    for i in range(1, len(a)):
        key, j = a[i], i
        while j > 0:
            n += 1
            if a[j - 1] <= key:
                break
            a[j] = a[j - 1]
            j -= 1
        a[j] = key
    return n


def fill(mode):
    if mode == 0:
        return list(range(N_SMALL))
    if mode == 1:
        return list(range(N_SMALL - 1, -1, -1))
    x, out = 12345, []
    for _ in range(N_SMALL):
        x = (x * 1664525 + 1013904223) & 0xFFFFFFFF
        out.append(x >> 16)
    return out


print("Searching 1000000 sorted numbers (0, 2, 4, ... 1999998):")
for t in (1999998, 1000000, 7):
    print(f"target {t}:")
    print(line("  linear search: ", linear(big, t)))
    print(line("  binary search: ", binary(big, t)))
print()
print("Insertion sort of 1000 numbers:")
for label, mode in (("  already sorted: ", 0), ("  reversed:       ", 1), ("  pseudo-random:  ", 2)):
    a = fill(mode)
    n = insertion(a)
    ok = a == sorted(a)
    print(f"{label}{n} comparisons")
    print(f"  (result is sorted: {'yes' if ok else 'NO'})")
