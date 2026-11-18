# challenge-sizeclass-model.py - an independent model of challenge-sizeclass.asm: two plain Python pools.
import sys

BIT = 0x80000000


class Pool:
    def __init__(self):
        self.cap, self.gens, self.val, self.free = 4, [0] * 4, [0] * 4, [0, 1, 2, 3]

    def alloc(self, v):
        if not self.free:
            self.free = list(range(self.cap, self.cap * 2))
            self.gens += [0] * self.cap
            self.val += [0] * self.cap
            self.cap *= 2
        i = self.free.pop(0)
        self.gens[i] += 1
        self.val[i] = v
        return i, self.gens[i]

    def ok(self, i, g):
        return i < self.cap and g % 2 == 1 and self.gens[i] == g

    def release(self, i):
        self.gens[i] += 1
        self.free.insert(0, i)


pools = [Pool(), Pool()]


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


def locate(i, g):
    c = 1 if i & BIT else 0
    return c, i & ~BIT, g


for raw in sys.stdin:
    line = raw.rstrip("\n")
    p = parse(line) if len(line) <= 64 else None
    cmd, a = p if p else (None, None)
    if cmd == "a" and len(a) == 2:
        size, v = a
        if size == 0 or size > 64:
            print("no size class for that size")
        else:
            c = 0 if size <= 16 else 1
            i, g = pools[c].alloc(v)
            print(f"handle {i | (BIT if c else 0)}:{g}")
    elif cmd in ("g", "f") and len(a) == 2:
        c, i, g = locate(*a)
        if not pools[c].ok(i, g):
            print("stale")
        elif cmd == "g":
            print(f"value {pools[c].val[i]}")
        else:
            pools[c].release(i)
            print("freed")
    elif cmd == "s" and not a:
        s, l = pools
        print(f"small {s.cap - len(s.free)} of {s.cap}, large {l.cap - len(l.free)} of {l.cap}")
    else:
        print("unknown command")
