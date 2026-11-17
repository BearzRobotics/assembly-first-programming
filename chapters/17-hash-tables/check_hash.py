#!/usr/bin/env python3
"""check_hash.py - independent models of the Chapter 17 experiments, compared with the assembly programs.

  hashq_0/1/2   the displacement histogram of 1000 keys under three hash functions
  churn_0/1     tombstones against backward shift, 20000 rounds of churn
  bench         the exact counts (the timing lines are not compared)

The models are written from the chapter's description, not from the assembly. Run:  python3 -I check_hash.py
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from model_words import Index, fnv1a   # noqa: E402

M32 = 0xFFFFFFFF
HERE = os.path.dirname(os.path.abspath(__file__))
failed = 0


def run(prog):
    return subprocess.run([os.path.join(HERE, prog)], capture_output=True, text=True, timeout=60).stdout


def check(ok, what, extra=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        print(extra)
        failed += 1


def two(x100):
    return f"{x100 // 100}.{x100 % 100:02d}"


# ---------------------------------------------------------------------------------------------- hashquality
def sum_hash(b):
    return sum(b) & M32


def h31(b):
    h = 0
    for c in b:
        h = (h * 31 + c) & M32
    return h


def hashq(which, n=1000):
    fn, name = {0: (fnv1a, "FNV-1a"), 1: (sum_hash, "sum of the bytes"), 2: (h31, "h * 31 + byte")}[which]
    idx = Index()
    for i in range(n):
        idx.insert(fn(b"key%d" % i), i)
    slots = len(idx.slots)
    mask = slots - 1
    hist = idx.displacements()
    maxd = 0
    total = 0
    for i, s in enumerate(idx.slots):
        if s is not None:
            d = (i - (s[0] & mask)) & mask
            maxd = max(maxd, d)
            total += d
    top = max(hist)
    out = [f"hash function: {name}", f"{n} keys in {slots} slots (load {n * 100 // slots}%)"]
    for d in range(0, min(maxd, 15) + 1):
        bars = (hist[d] * 40 + top - 1) // top
        out.append(f"displacement {d:2d}: {hist[d]:5d} " + "#" * bars)
    out.append("(a displacement of 15 means 15 or more)")
    out.append(f"longest displacement: {maxd}")
    out.append(f"average displacement: {two(total * 100 // n)}")
    return "\n".join(out) + "\n"




# ---------------------------------------------------------------------------------------------- churn
def churn(mode, LIVE=512, ROUNDS=20000):
    S = 1024
    table = [0] * S
    st = {"used": 0, "rebuilds": 0, "rng": 12345, "next": 2}

    def home(k):
        return ((k * 0x9E3779B1) & M32) >> 22

    def insert(k):
        i, tomb = home(k), -1
        while table[i] != 0:
            if mode == 0 and table[i] == 1 and tomb < 0:
                tomb = i
            i = (i + 1) & (S - 1)
        if tomb >= 0:
            i = tomb
        else:
            st["used"] += 1
        table[i] = k

    def delete(k):
        i = home(k)
        while table[i] != k:
            i = (i + 1) & (S - 1)
        if mode == 0:
            table[i] = 1
            return
        hole, j = i, i
        while True:
            j = (j + 1) & (S - 1)
            if table[j] == 0:
                break
            if ((j - home(table[j])) & (S - 1)) >= ((j - hole) & (S - 1)):
                table[hole] = table[j]
                hole = j
        table[hole] = 0

    def fresh():
        k = st["next"]
        st["next"] += 7
        return k

    def rnd():
        st["rng"] = (st["rng"] * 1664525 + 1013904223) & M32
        return st["rng"] >> 8

    def missing(k):
        i, n = home(k), 1
        while table[i] != 0:
            if n >= S:
                return n
            i = (i + 1) & (S - 1)
            n += 1
        return n

    live = []
    for _ in range(LIVE):
        k = fresh()
        live.append(k)
        insert(k)
    total = longest = 0
    for r in range(ROUNDS):
        p = rnd() % LIVE
        delete(live[p])
        if mode == 0 and st["used"] >= S * 3 // 4:
            live[p] = 0
            st["rebuilds"] += 1
            for i in range(S):
                table[i] = 0
            st["used"] = 0
            for k in live:
                if k:
                    insert(k)
        k = fresh()
        live[p] = k
        insert(k)
        m = missing(1000000000 + r * 8)
        total += m
        longest = max(longest, m)
    tombs, empty = table.count(1), table.count(0)
    return "\n".join([
        "deletion: tombstones" if mode == 0 else "deletion: backward shift",
        f"live keys:   {S - tombs - empty}",
        f"tombstones:  {tombs}",
        f"empty slots: {empty}",
        f"a lookup of a missing key read on average {two(total * 100 // ROUNDS)} slots",
        f"the longest one read {longest} slots",
        f"table rebuilds: {st['rebuilds']}",
    ]) + "\n"




# ---------------------------------------------------------------------------------------------- bench (counts only)
def bench():
    n = 5000
    keys = [b"name%d" % i for i in range(n)]
    idx = Index()
    for i, k in enumerate(keys):
        idx.insert(fnv1a(k), i)
    mask = len(idx.slots) - 1
    slots_read = compared = false = 0
    for i in range(n):
        row = (i * 1237) % n
        key = keys[row]
        h = fnv1a(key)
        j = h & mask
        while True:
            slots_read += 1
            s = idx.slots[j]
            if s is None:
                break
            if s[0] == h:
                compared += 1
                if keys[s[1]] == key:
                    break
                false += 1
            j = (j + 1) & mask
    examined = sum(((i * 1237) % n) + 1 for i in range(n))
    return [f"{n} names, {n} lookups",
            f"linear search:  examined {examined} names in all",
            f"hash index:    read {slots_read} slots and compared {compared} keys; the stored hash matched a different key {false} times"]


def main():
    for k in (0, 1, 2):
        want, got = hashq(k), run(f"hashq_{k}")
        check(want == got, f"hashq_{k}: the histogram equals the model's", f"--- model\n{want}--- program\n{got}")
    for k in (0, 1):
        want, got = churn(k), run(f"churn_{k}")
        check(want == got, f"churn_{k}: the statistics equal the model's", f"--- model\n{want}--- program\n{got}")
    got = [l for l in run("bench").split("\n") if "took" not in l and "faster" not in l and l]
    check(got == bench(), "bench: the counts equal the model's", f"--- model\n{bench()}\n--- program\n{got}")
    print("FAIL" if failed else "pass  all experiment programs agree with their models")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
