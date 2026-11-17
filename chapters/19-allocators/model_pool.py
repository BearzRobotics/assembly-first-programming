# model_pool.py - an independent model of pool.asm: lists and dictionaries, no bit tricks.
# A slot is free or in use; the free list is a Python list (head first); a handle is (index, generation).
import sys

CAP0 = 4
cap = CAP0
gens = [0] * cap
value = [0] * cap
free = list(range(cap))          # the free list, head first
maps = 2                         # pool_init makes two mappings; every growth makes two more


def parse(line):
    if not line:
        return None
    if len(line) == 1:
        return line, []
    if line[1] != " ":
        return None
    nums = []
    for tok in line[2:].split(" "):
        if tok == "" or any(c not in "0123456789" for c in tok) or int(tok) >= 2**32:
            return None
        nums.append(int(tok))
    return (line[0], nums) if len(nums) <= 3 else None


def valid(i, g):
    return i < cap and g % 2 == 1 and gens[i] == g


for raw in sys.stdin:
    line = raw.rstrip("\n")
    p = parse(line) if len(line) <= 64 else None
    cmd, a = p if p else (None, None)
    if cmd == "n" and len(a) == 1:
        if not free:                                    # full: double, chain the new slots in order
            free = list(range(cap, cap * 2))
            gens += [0] * cap
            value += [0] * cap
            cap *= 2
            maps += 2
        i = free.pop(0)
        gens[i] += 1
        value[i] = a[0]
        print(f"handle {i}:{gens[i]}")
    elif cmd == "g" and len(a) == 2:
        print(f"value {value[a[0]]}" if valid(*a) else "stale")
    elif cmd == "f" and len(a) == 2:
        if valid(*a):
            gens[a[0]] += 1
            free.insert(0, a[0])
            print("freed")
        else:
            print("stale")
    elif cmd == "p" and not a:
        print("slots: " + "".join(f"[{value[i]}]" if gens[i] % 2 else "[.]" for i in range(cap)))
        print("gens: " + " ".join(str(g) for g in gens))
        print("free: " + (" -> ".join(str(i) for i in free) + " -> end" if free else "(none)"))
    elif cmd == "s" and not a:
        print(f"{cap - len(free)} in use of {cap} slots, mmap calls {maps}")
    else:
        print("unknown command")
