#!/usr/bin/env python3
"""render_trace.py - draw the raw output of ./trace as the ASCII diagrams of Chapter 20.   usage: ./trace < input | render_trace.py

The assembly program prints what the sort routine did (numbers only); this script only draws. It never sorts anything itself.
"""
import sys

W = 4  # the width of one cell


def row(cells, fmt):
    return "".join(fmt(c) for c in cells)


def quick_box(vals, marks_top, marks_bottom, lo, hi):
    n = len(vals)
    idx = "index " + "".join(f"{i:>{W}}" for i in range(n))
    bar = "      " + "+---" * n + "+"
    body = "      " + "".join(f"|{v:>3}" for v in vals) + "|"

    def marker_line(marks):
        cells = [""] * n
        for pos, text in marks:
            cells[pos] = (cells[pos] + text) if cells[pos] else text
        if not any(cells):
            return None
        return "      " + "".join(f" {c:<3}" if c else "    " for c in cells)

    out = [idx, bar, body, bar]
    for m in (marker_line(marks_top), marker_line(marks_bottom)):
        if m:
            out.append(m.rstrip())
    return out


def render_quick(lines):
    ev = [l for l in lines if l.startswith("E")]
    out = []
    for l in ev:
        head, arr = l.split(" : ")
        tag, lo, hi, i, j = head.split()
        lo, hi, i, j = int(lo), int(hi), int(i), int(j)
        vals = [int(x) for x in arr.split()]
        kind = tag[1]
        if kind == "1":
            mid = (lo + hi) >> 1
            out.append(f"Partition of indexes {lo}..{hi}. Median of three: pivot {vals[hi - 1]} parked at index {hi - 1}.")
            out += quick_box(vals, [(lo, "lo"), (hi, "hi"), (hi - 1, "P")], [], lo, hi)
        elif kind == "2":
            out.append(f"i stopped at index {i} ({vals[i]}), j at index {j} ({vals[j]}): both on the wrong side, swap them.")
            out += quick_box(vals, [(lo, "lo"), (hi, "hi"), (hi - 1, "P")], [(i, "i")] + ([(j, "j")]), lo, hi)
        else:
            out.append(f"i and j crossed. The pivot goes to index {i}: left of it nothing is larger, right nothing is smaller.")
            out += quick_box(vals, [(lo, "lo"), (hi, "hi"), (i, "P")], [], lo, hi)
        out.append("")
    return out


def runs(order, size):
    return [order[k:k + size] for k in range(0, len(order), size)]


def render_merge(lines):
    keys = [int(x) for x in lines[0].split(":")[1].split()]
    n = len(keys)
    out = []
    steps = [(1, list(range(n)))]
    for l in lines:
        if l.startswith("M "):
            head, arr = l.split(" : ")
            steps.append((int(head.split()[1]) * 2, [int(x) for x in arr.split()]))
    out.append("      index " + "".join(f"{i:>{W}}" for i in range(n)))
    out.append("      key   " + "".join(f"{k:>{W}}" for k in keys))
    out.append("")
    for size, order in steps:
        label = "start " if size == 1 else f"runs of {size}"
        top = "".join("|" + "".join(f"{x:>{W - 1}} " for x in r) for r in runs(order, size)) + "|"
        bot = "".join("|" + "".join(f"{keys[x]:>{W - 1}} " for x in r) for r in runs(order, size)) + "|"
        out.append(f"{label:<9} idx {top}")
        out.append(f"{'':<9} key {bot}")
        out.append("")
    return out


def main():
    lines = [l.rstrip("\n") for l in sys.stdin if l.strip()]
    if any(l.startswith("E") for l in lines):
        out = render_quick(lines)
    else:
        out = render_merge(lines)
    print("\n".join(out).rstrip())


main()
