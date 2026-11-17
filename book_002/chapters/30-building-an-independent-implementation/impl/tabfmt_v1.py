#!/usr/bin/env python3
"""tabfmt_v1.py - the first implementation, written from spec version 1 only (spec/tabfmt-spec-v1.md).
Procedure: only specification version 1 is consulted (see records/tabfmt-v2.md for the limits of that claim)."""
import os
import re
import sys


def die(msg, code):
    sys.stderr.write("tabfmt: " + msg + "\n")
    sys.exit(code)


def main(argv):
    sep, maxw, right, header, name = "\t", 0, False, False, None
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "-s":
            i += 1
            if i >= len(argv):
                die("option -s needs an argument", 2)
            if len(argv[i]) != 1:
                die("separator must be one character", 2)
            sep = argv[i]
        elif a == "-w":
            i += 1
            if i >= len(argv):
                die("option -w needs an argument", 2)
            maxw = int(argv[i])
        elif a == "-r":
            right = True
        elif a == "-H":
            header = True
        elif a.startswith("-") and a != "-":
            die("unknown option " + a[:2], 2)
        else:
            name = a
        i += 1

    try:
        raw = sys.stdin.buffer.read() if name in (None, "-") else open(name, "rb").read()
        text = raw.decode("utf-8")                    # the spec says: characters, so decode
    except OSError as e:
        die(name + ": " + os.strerror(e.errno), 1)

    lines = text.split("\n")
    if lines[-1] == "":
        lines.pop()
    rows = []
    for n, line in enumerate(lines, 1):
        if len(line) > 4096:
            die("line %d is too long" % n, 3)
        rows.append(None if line == "" else line.split(sep))

    ncols = max([len(r) for r in rows if r is not None] or [0])
    cut = lambda f: f if maxw == 0 or len(f) <= maxw else f[: maxw - 1] + "~"
    widths = [0] * ncols
    for r in rows:
        for j, f in enumerate(r or []):
            widths[j] = max(widths[j], len(cut(f)))
    numeric = [True] * ncols
    for k, r in enumerate(rows):
        if r is None or (k == 0 and header):
            continue
        for j in range(ncols):
            cell = r[j] if j < len(r) else ""
            if not re.fullmatch(r"-?[0-9]+", cell):
                numeric[j] = False

    out = []
    for k, r in enumerate(rows):
        if r is None:
            out.append("")
        else:
            cells = []
            for j, f in enumerate(r):
                f = cut(f)
                cells.append(f.rjust(widths[j]) if right and numeric[j] else f.ljust(widths[j]))
            out.append("  ".join(cells).rstrip(" "))
        if k == 0 and header:
            out.append("  ".join("-" * w for w in widths))
    sys.stdout.buffer.write("".join(l + "\n" for l in out).encode("utf-8"))


if __name__ == "__main__":
    main(sys.argv[1:])
