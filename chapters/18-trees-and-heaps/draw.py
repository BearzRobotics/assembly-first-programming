#!/usr/bin/env python3
"""draw.py - draws the trees of this chapter as text, so the pictures in the README are made by a program and checked by
tools/check_prose.py instead of drawn by hand and left to drift.

  python3 draw.py heap "2 5 3 9 6 4 8"             the array with its indexes, then the tree it stands for
  python3 draw.py push "2 5 3 9 6 4 8" 1           push 1: append, then every step of the sift-up (the moved element in parentheses)
  python3 draw.py pop "1 2 3 5 6 4 8 9"            pop: the last element moves to the root, then every step of the sift-down
  python3 draw.py bst 50 30 70 20 40 60 80         the binary search tree made by inserting the keys in this order
  python3 draw.py bst-delete "50 30 70 20 40 60 80" 50      the tree before and after deleting a key
  python3 draw.py walk 50 30 70 20 40               the in-order walk with an explicit stack, step by step

Trees are laid out by in-order position: every node gets the next free column, so a parent sits over the middle of its subtree.
A heap's element is shown by its priority only. Every swap is one step of the "hole" the library moves, written as a swap so
that each intermediate state is a whole array you can read.
"""
import sys

UNIT = 6                                     # columns per node


def layout(children, root, label):
    """children(i) -> (left, right) as indices or None. Returns lines of text."""
    cols, depth = {}, {}
    nxt = [0]

    def walk(i, d):
        l, r = children(i)
        if l is not None:
            walk(l, d + 1)
        cols[i] = nxt[0]
        nxt[0] += 1
        depth[i] = d
        if r is not None:
            walk(r, d + 1)
    walk(root, 0)
    height = max(depth.values()) + 1
    rows = [[" "] * (nxt[0] * UNIT + 2) for _ in range(2 * height - 1)]

    def put(row, col, text):
        for k, ch in enumerate(text):
            rows[row][col + k] = ch
    for i in cols:
        text = label(i)
        centre = cols[i] * UNIT + UNIT // 2
        put(2 * depth[i], centre - len(text) // 2, text)
        l, r = children(i)
        if l is not None:
            put(2 * depth[i] + 1, (centre + cols[l] * UNIT + UNIT // 2) // 2, "/")
        if r is not None:
            put(2 * depth[i] + 1, (centre + cols[r] * UNIT + UNIT // 2) // 2 + 1, "\\")
    return ["".join(r).rstrip() for r in rows]


def heap_lines(vals, mark=()):
    n = len(vals)
    ch = lambda i: (2 * i + 1 if 2 * i + 1 < n else None, 2 * i + 2 if 2 * i + 2 < n else None)
    lab = lambda i: f"({vals[i]})" if i in mark else str(vals[i])
    return layout(ch, 0, lab) if n else ["(empty)"]


def strip(vals, mark=()):
    idx = "index: " + "".join(f"{i:>5}" for i in range(len(vals)))
    val = "value: " + "".join(f"{('(%d)' % v) if i in mark else v:>5}" for i, v in enumerate(vals))
    return [idx, val]


def show_heap(title, vals, mark=()):
    print(title)
    print("\n".join(strip(vals, mark)))
    print()
    print("\n".join(heap_lines(vals, mark)))
    print()


def bst_insert(nodes, key):
    nodes.append([key, None, None])
    i = len(nodes) - 1
    if i == 0:
        return
    cur = 0
    while True:
        side = 1 if key < nodes[cur][0] else 2
        if nodes[cur][side] is None:
            nodes[cur][side] = i
            return
        cur = nodes[cur][side]


def bst_lines(nodes, root):
    if root is None:
        return ["(empty)"]
    return layout(lambda i: (nodes[i][1], nodes[i][2]), root, lambda i: str(nodes[i][0]))


def bst_delete(nodes, root, key):
    parent, cur, left_of = None, root, False
    while cur is not None and nodes[cur][0] != key:
        parent, left_of = cur, key < nodes[cur][0]
        cur = nodes[cur][1] if left_of else nodes[cur][2]
    if cur is None:
        return root
    l, r = nodes[cur][1], nodes[cur][2]
    if l is not None and r is not None:
        sp, s = cur, r
        while nodes[s][1] is not None:
            sp, s = s, nodes[s][1]
        nodes[cur][0] = nodes[s][0]
        if sp == cur:
            nodes[cur][2] = nodes[s][2]
        else:
            nodes[sp][1] = nodes[s][2]
        return root
    child = l if l is not None else r
    if parent is None:
        return child
    nodes[parent][1 if left_of else 2] = child
    return root


def main():
    mode = sys.argv[1]
    if mode == "heap":
        show_heap("the heap:", [int(x) for x in sys.argv[2].split()])
    elif mode == "push":
        h = [int(x) for x in sys.argv[2].split()]
        x = int(sys.argv[3])
        h.append(x)
        i = len(h) - 1
        show_heap(f"push {x}: append it at index {i}", h, {i})
        step = 0
        while i > 0 and h[(i - 1) // 2] > h[i]:
            p = (i - 1) // 2
            step += 1
            h[i], h[p] = h[p], h[i]
            show_heap(f"step {step}: parent {h[i]} > {x}, swap with index {p}", h, {p})
            i = p
        print("done: the parent is not larger" if i else "done: reached the root")
    elif mode == "pop":
        h = [int(x) for x in sys.argv[2].split()]
        show_heap(f"pop: the smallest, {h[0]}, is at the root", h, {0})
        h[0] = h[-1]
        h.pop()
        show_heap("the last element moves to the root", h, {0})
        i, step = 0, 0
        while True:
            c = 2 * i + 1
            if c >= len(h):
                break
            if c + 1 < len(h) and h[c + 1] < h[c]:
                c += 1
            if h[i] <= h[c]:
                break
            step += 1
            h[i], h[c] = h[c], h[i]
            show_heap(f"step {step}: swap with the smaller child, index {c}", h, {c})
            i = c
        print("done: no child is smaller")
    elif mode == "walk":
        nodes = []
        for k in (int(x) for x in sys.argv[2:]):
            bst_insert(nodes, k)
        stack, cur, step, visited = [], 0, 0, []
        print(f"{'step':>4}  {'action':<22} {'stack (top on the right)':<26} visited so far")
        while True:
            while cur is not None:
                stack.append(cur)
                step += 1
                print(f"{step:>4}  {'push ' + str(nodes[cur][0]) + ', go left':<22} {' '.join(str(nodes[i][0]) for i in stack):<26} {' '.join(map(str, visited))}")
                cur = nodes[cur][1]
            if not stack:
                break
            i = stack.pop()
            visited.append(nodes[i][0])
            step += 1
            print(f"{step:>4}  {'pop ' + str(nodes[i][0]) + ', visit it':<22} {' '.join(str(nodes[j][0]) for j in stack):<26} {' '.join(map(str, visited))}")
            cur = nodes[i][2]
        step += 1
        print(f"{step:>4}  {'stack empty: done':<22}")
    elif mode in ("bst", "bst-delete"):
        keys = [int(x) for x in (sys.argv[2].split() if mode == "bst-delete" else sys.argv[2:])]
        nodes = []
        for k in keys:
            bst_insert(nodes, k)
        if mode == "bst":
            print("\n".join(bst_lines(nodes, 0)))
        else:
            d = int(sys.argv[3])
            print("before:")
            print("\n".join(bst_lines(nodes, 0)))
            root = bst_delete(nodes, 0, d)
            print()
            print(f"after deleting {d}:")
            print("\n".join(bst_lines(nodes, root)))
    else:
        sys.exit(__doc__)


main()
