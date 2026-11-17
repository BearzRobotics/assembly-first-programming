#!/usr/bin/env python3
"""model_heap.py - an independent model of heap.asm: the same commands, the same output, written from the rules in the
chapter and not from the assembly. Elements are Python integers prio << 32 | payload (the same 64-bit view the program
uses), the heap is a list, and every comparison of two elements is counted the way pq_functions.inc counts it.
Usage: python3 model_heap.py < commands
"""
import sys

cmps = 0
heap = []


def lt(a, b):
    global cmps
    cmps += 1
    return a < b


def sift_up(h, i):
    x = h[i]
    while i > 0:
        p = (i - 1) // 2
        global cmps
        cmps += 1
        if h[p] <= x:
            break
        h[i] = h[p]
        i = p
    h[i] = x


def sift_down(h, n, i):
    global cmps
    x = h[i]
    while True:
        c = 2 * i + 1
        if c >= n:
            break
        if c + 1 < n:
            cmps += 1
            if not (h[c + 1] >= h[c]):
                c += 1
        cmps += 1
        if x <= h[c]:
            break
        h[i] = h[c]
        i = c
    h[i] = x


def heapify(h):
    n = len(h)
    for i in range(n // 2 - 1, -1, -1):
        sift_down(h, n, i)


def heapsort_desc(h):
    heapify(h)
    end = len(h)
    while end > 1:
        end -= 1
        h[0], h[end] = h[end], h[0]
        sift_down(h, end, 0)


def pair(x):
    return f"{x >> 32}:{x & 0xFFFFFFFF}"


def draw(h, n, i, depth, out):
    if i >= n:
        return
    draw(h, n, 2 * i + 2, depth + 1, out)
    out.append("    " * depth + pair(h[i]))
    draw(h, n, 2 * i + 1, depth + 1, out)


def numbers(tokens, cap):
    if len(tokens) > cap:
        return None
    vals = []
    for t in tokens:
        if not t.isascii() or not t.isdigit() or int(t) > 0xFFFFFFFF:
            return None
        vals.append(int(t))
    return vals


def main():
    global heap, cmps
    out = []
    for raw in sys.stdin.read().split("\n")[:-1] if sys.stdin else []:
        line = raw
        if line == "":
            out.append("unknown command")
            continue
        c = line[0]
        rest = line[1:]
        if c == "e":
            v = numbers(rest.split(), 2)
            if v is None or len(v) != 2:
                out.append("bad arguments")
                continue
            heap.append(v[0] << 32 | v[1])
            sift_up(heap, len(heap) - 1)
            out.append(f"pushed {v[0]}:{v[1]}")
        elif c in "bB":
            v = numbers(rest.split(), 64)
            if v is None:
                out.append("bad arguments")
                continue
            before = cmps
            elems = [x << 32 | i for i, x in enumerate(v)]
            if c == "b":
                heap = elems
                heapify(heap)
                out.append(f"heapify: {len(v)} elements, {cmps - before} comparisons")
            else:
                heap = []
                for e in elems:
                    heap.append(e)
                    sift_up(heap, len(heap) - 1)
                out.append(f"pushes: {len(v)} elements, {cmps - before} comparisons")
        elif len(line) != 1:
            out.append("unknown command")
        elif c == "x":
            if not heap:
                out.append("empty")
            else:
                top = heap[0]
                last = heap.pop()
                if heap:
                    heap[0] = last
                    sift_down(heap, len(heap), 0)
                out.append("popped " + pair(top))
        elif c == "k":
            out.append("smallest " + pair(heap[0]) if heap else "empty")
        elif c == "s":
            if not heap:
                out.append("array: (empty)")
            else:
                out.append("array: " + " ".join(pair(x) for x in heap))
                draw(heap, len(heap), 0, 0, out)
        elif c == "o":
            before = cmps
            cp = list(heap)
            if cp:
                heapsort_desc(cp)
                out.append("heapsort, largest first: " + " ".join(pair(x) for x in cp))
                out.append(f"heapsort: {len(cp)} elements, {cmps - before} comparisons")
            else:
                out.append("heapsort, largest first:")
        elif c == "c":
            out.append(f"comparisons: {cmps}")
        elif c == "l":
            out.append("element: payload at 0 (4 bytes), priority at 4 (4 bytes), 8 bytes in all")
        else:
            out.append("unknown command")
    print("\n".join(out))


main()
