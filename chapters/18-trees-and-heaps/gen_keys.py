# gen_keys.py MODE N [SEED] - insert commands for bst.asm, followed by h (height) and c (comparisons).
#   sorted    1, 2, 3, ... N          (every key is larger than all before it)
#   reverse   N, N-1, ... 1
#   shuffled  the keys 1..N in a random order (SEED picks which; default 1)
#   balanced  the keys 1..N in the order that builds the shortest possible tree (the middle first, then the middle of each half)
import random, sys
mode, n = sys.argv[1], int(sys.argv[2])
seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1
keys = list(range(1, n + 1))
if mode == "reverse":
    keys.reverse()
elif mode == "shuffled":
    random.Random(seed).shuffle(keys)
elif mode == "balanced":
    out, todo = [], [(1, n)]
    while todo:
        lo, hi = todo.pop(0)
        if lo > hi:
            continue
        mid = (lo + hi) // 2
        out.append(mid)
        todo += [(lo, mid - 1), (mid + 1, hi)]
    keys = out
elif mode != "sorted":
    sys.exit("modes: sorted reverse shuffled balanced")
for k in keys:
    print(f"i {k}")
print("h")
print("c")
