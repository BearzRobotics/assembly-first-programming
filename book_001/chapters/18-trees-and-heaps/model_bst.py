#!/usr/bin/env python3
"""model_bst.py - an independent model of bst.asm: the same commands and the same output, written from the rules in the
chapter. Nodes are Python lists [key, payload, left, right] in a list (indices as links, None for "no child"), deleted
slots go on a free list chained through `left`, equal keys go right, and every key comparison is counted.
Usage: python3 model_bst.py < commands
"""
import sys
sys.setrecursionlimit(1_000_000)

MASK = 0xFFFFFFFF
FRAME = 32
nodes = []
root = None
free = None
count = 0
cmps = 0


def cmp(a, b):
    global cmps
    cmps += 1
    return (a > b) - (a < b)


def insert(key, payload):
    global root, free, count
    if free is not None:
        idx = free
        free = nodes[idx][2]
        nodes[idx] = [key, payload, None, None]
    else:
        nodes.append([key, payload, None, None])
        idx = len(nodes) - 1
    count += 1
    if root is None:
        root = idx
        return idx
    cur = root
    while True:
        c = cmp(key, nodes[cur][0])
        side = 2 if c < 0 else 3
        if nodes[cur][side] is None:
            nodes[cur][side] = idx
            return idx
        cur = nodes[cur][side]


def find(key):
    before = cmps
    cur = root
    while cur is not None:
        c = cmp(key, nodes[cur][0])
        if c == 0:
            return cur, cmps - before
        cur = nodes[cur][2] if c < 0 else nodes[cur][3]
    return None, cmps - before


def release(idx):
    global free, count
    nodes[idx][2] = free
    free = idx
    count -= 1


def remove(key):
    global root
    parent, cur, is_left = None, root, False
    while cur is not None:
        c = cmp(key, nodes[cur][0])
        if c == 0:
            break
        parent = cur
        is_left = c < 0
        cur = nodes[cur][2] if c < 0 else nodes[cur][3]
    if cur is None:
        return False
    left, right = nodes[cur][2], nodes[cur][3]
    if left is not None and right is not None:
        sp, s = cur, right
        while nodes[s][2] is not None:
            sp, s = s, nodes[s][2]
        nodes[cur][0], nodes[cur][1] = nodes[s][0], nodes[s][1]
        if sp == cur:
            nodes[cur][3] = nodes[s][3]
        else:
            nodes[sp][2] = nodes[s][3]
        release(s)
    else:
        child = left if left is not None else right
        if parent is None:
            root = child
        elif is_left:
            nodes[parent][2] = child
        else:
            nodes[parent][3] = child
        release(cur)
    return True


def height(i):
    return 0 if i is None else 1 + max(height(nodes[i][2]), height(nodes[i][3]))


def inorder(i, out):
    if i is None:
        return
    inorder(nodes[i][2], out)
    out.append(nodes[i][0])
    inorder(nodes[i][3], out)


def draw(i, depth, out):
    if i is None:
        return
    draw(nodes[i][3], depth + 1, out)
    out.append("    " * depth + str(nodes[i][0]))
    draw(nodes[i][2], depth + 1, out)


def link(x):
    return "-" if x is None else str(x)


def arg(line):
    if len(line) < 3 or line[1] != " " or not line[2:].isascii() or not line[2:].isdigit() or int(line[2:]) > MASK:
        return None
    return int(line[2:])


def main():
    out = []
    for line in sys.stdin.read().split("\n")[:-1]:
        if not line:
            out.append("unknown command")
            continue
        c = line[0]
        if c in "ifd":
            k = arg(line)
            if k is None:
                out.append("bad arguments")
            elif c == "i":
                idx = insert(k, (2 * k) & MASK)
                out.append(f"inserted {k} (node {idx})")
            elif c == "f":
                idx, n = find(k)
                if idx is None:
                    out.append(f"{k} not found after {n} comparisons")
                else:
                    out.append(f"found {k} at node {idx} (payload {nodes[idx][1]}) after {n} comparisons")
            else:
                out.append(f"deleted {k}" if remove(k) else f"{k} not found")
        elif len(line) != 1:
            out.append("unknown command")
        elif c == "p":
            keys = []
            inorder(root, keys)
            out.append("in order:" + ("".join(" " + str(k) for k in keys) if keys else " (empty)"))
        elif c == "m":
            if root is None:
                out.append("empty")
            else:
                lo = root
                while nodes[lo][2] is not None:
                    lo = nodes[lo][2]
                hi = root
                while nodes[hi][3] is not None:
                    hi = nodes[hi][3]
                out.append(f"min {nodes[lo][0]}, max {nodes[hi][0]}")
        elif c == "h":
            out.append(f"height {height(root)}, {count} nodes")
        elif c == "s":
            if root is None:
                out.append("(empty)")
            else:
                draw(root, 0, out)
        elif c == "v":
            out.append(f"root {link(root)} free {link(free)} count {count} slots {len(nodes)}")
            for i, (k, p, l, r) in enumerate(nodes):
                out.append(f"  {i}: key {k} payload {p} left {link(l)} right {link(r)}")
        elif c == "r":
            d = height(root)
            out.append(f"recursive walk: {count} nodes, deepest {d} calls, {FRAME} bytes per call, {FRAME * d} bytes of stack")
        elif c == "c":
            out.append(f"comparisons: {cmps}")
        elif c == "l":
            out.append("node: key at 0, payload at 4, left at 8, right at 12, 16 bytes; tree descriptor: 56 bytes")
        else:
            out.append("unknown command")
    print("\n".join(out))


main()
