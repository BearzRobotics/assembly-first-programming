#!/usr/bin/env python3
"""tabfmt.py - the implementation of spec version 2 (spec/tabfmt-spec.md).  Written from the specification and the test results only.
Deliberate deviation D1 (deviations.md): a -w value that is not a plain integer is a usage error here."""
import os
import re
import sys

MAXLINE = 4096


def die(msg, code):
    sys.stderr.write("tabfmt: " + msg + "\n")
    sys.exit(code)


def parse_options(argv):
    """R1: GNU getopt behaviour for the option string ':s:w:rH' (permutation, bundling, '--'); R4: first error ends."""
    opts = {"sep": b"\t", "maxw": 0, "right": False, "header": False}
    files = []
    i = 0
    while i < len(argv):
        a = argv[i]
        i += 1
        if a == "--":
            files += argv[i:]
            break
        if len(a) < 2 or a[0] != "-":
            files.append(a)
            continue
        k = 1
        while k < len(a):
            c = a[k]
            k += 1
            if c in "sw":
                if k < len(a):
                    val, k = a[k:], len(a)
                elif i < len(argv):
                    val = argv[i]
                    i += 1
                else:
                    die("option -%s needs an argument" % c, 2)
                if c == "s":
                    raw = os.fsencode(val)
                    if len(raw) != 1:
                        die("separator must be one character", 2)
                    opts["sep"] = raw
                else:
                    opts["maxw"] = parse_width(val)
            elif c == "r":
                opts["right"] = True
            elif c == "H":
                opts["header"] = True
            else:
                die("unknown option -%s" % c, 2)
    return opts, files


def parse_width(text):
    """R13 with deviation D1: only an optional sign and digits are accepted."""
    if not re.fullmatch(r"[+-]?[0-9]+", text):
        die("bad width", 2)
    n = int(text)
    if n < 0:
        die("bad width", 2)
    return n


def read_input(name):
    if name is None or name == "-":
        return sys.stdin.buffer.read()
    try:
        with open(name, "rb") as f:
            return f.read()
    except IsADirectoryError:
        return b""                                   # R5
    except OSError as e:
        die("%s: %s" % (name, os.strerror(e.errno)), 1)


def main(argv):
    opts, files = parse_options(argv)
    if len(files) > 1:
        die("too many arguments", 2)
    data = read_input(files[0] if files else None)

    raw_lines = data.split(b"\n")                    # R6
    if raw_lines[-1] == b"":
        raw_lines.pop()
    rows = []
    for n, raw in enumerate(raw_lines, 1):
        if len(raw) >= MAXLINE:                      # R7
            die("line %d is too long" % n, 3)
        if raw.endswith(b"\r"):                      # R8
            raw = raw[:-1]
        raw = raw.split(b"\0", 1)[0]                 # R9
        rows.append(None if raw == b"" else raw.split(opts["sep"]))   # R10, R11

    maxw = opts["maxw"]

    def cut(f):                                      # R13
        return f if maxw == 0 or len(f) <= maxw else f[: maxw - 1] + b"~"

    ncols = max([len(r) for r in rows if r is not None] or [0])
    widths = [0] * ncols
    for r in rows:                                   # R12, R14
        for j, f in enumerate(r or []):
            widths[j] = max(widths[j], len(cut(f)))

    numeric = [False] * ncols                        # R16
    nonnum = [False] * ncols
    for k, r in enumerate(rows):
        if r is None or (k == 0 and opts["header"]):
            continue
        for j, f in enumerate(r):
            if f:
                if re.fullmatch(rb"-?[0-9]+", f):
                    numeric[j] = True
                else:
                    nonnum[j] = True
    numeric = [a and not b for a, b in zip(numeric, nonnum)]

    out = []
    for k, r in enumerate(rows):
        if r is None:
            out.append(b"")
        else:
            cells = []
            for j, f in enumerate(r):
                f = cut(f)
                cells.append(f.rjust(widths[j]) if opts["right"] and numeric[j] else f.ljust(widths[j]))
            out.append(b"  ".join(cells).rstrip(b" "))     # R15
        if k == 0 and opts["header"]:                      # R17
            out.append(b"  ".join(b"-" * w for w in widths))
    sys.stdout.buffer.write(b"".join(l + b"\n" for l in out))


if __name__ == "__main__":
    main(sys.argv[1:])
