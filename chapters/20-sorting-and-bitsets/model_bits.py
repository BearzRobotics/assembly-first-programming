#!/usr/bin/env python3
"""model_bits.py - an independent model of bits.asm: a bitset as a plain Python list of 0s and 1s.   usage: model_bits.py < commands"""
import sys

sets = {"A": [], "B": [], "C": []}


def parse(rest):
    out = []
    for t in rest.split(" "):
        if t == "":
            continue
        if not t.isdigit() or int(t) > 4294967295 or not t.isascii():
            return None
        out.append(int(t))
    return out


for line in sys.stdin.read().splitlines():
    if not line:
        continue
    cmd = line[0]
    if cmd in "oxm":
        a, b = sets["A"], sets["B"]
        if len(a) != len(b):
            print("lengths differ")
            continue
        if cmd == "o":
            sets["C"] = [x | y for x, y in zip(a, b)]
        elif cmd == "x":
            sets["C"] = [x & y for x, y in zip(a, b)]
        else:
            sets["C"] = [x & (1 - y) for x, y in zip(a, b)]
        print("ok")
        continue
    if len(line) < 3 or line[2] not in "ABC":
        print("unknown set")
        continue
    name = line[2]
    s = sets[name]
    nums = parse(line[4:] if len(line) >= 4 else "")
    if nums is None:
        print("bad number")
        continue
    n = len(nums)
    if cmd == "p":
        if n < 1:
            print("bad number")
        elif nums[0] > 1:
            print("bad bit")
        else:
            s.append(nums[0]); print("ok")
    elif cmd in "scg":
        if n < 1:
            print("bad number")
        elif nums[0] >= len(s):
            print("past the end")
        else:
            i = nums[0]
            print(f"old {s[i]}")
            s[i] = 1 if cmd == "s" else 0 if cmd == "c" else 1 - s[i]
    elif cmd == "t":
        if n < 1:
            print("bad number")
        else:
            print(f"bit {s[nums[0]] if nums[0] < len(s) else 0}")
    elif cmd == "k":
        print(f"count {sum(s)}")
    elif cmd == "n":
        if n < 1:
            print("bad number")
        else:
            nxt = next((i for i in range(nums[0], len(s)) if s[i]), None)
            print("next none" if nxt is None else f"next {nxt}")
    elif cmd == "i":
        if n < 2:
            print("bad number")
        elif nums[1] > 1:
            print("bad bit")
        elif nums[0] > len(s):
            print("bad index")
        else:
            s.insert(nums[0], nums[1]); print("ok")
    elif cmd == "d":
        if n < 1:
            print("bad number")
        elif nums[0] >= len(s):
            print("bad index")
        else:
            print(f"removed {s.pop(nums[0])}")
    elif cmd == "w":
        print(f"{name} len {len(s)} count {sum(s)} bits {''.join(map(str, s)) if s else '-'}")
    else:
        print("unknown command")
