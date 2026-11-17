#!/usr/bin/env python3
"""Exercise 1: how many system calls does zcat make for a 1 MiB file? Prints the counts (read/write calls on the file and on
standard output) for zcat, zcat -n, and GNU cat, from strace. Usage: ex1_reads.py [BINDIR]"""
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", "..", "chapters", "31-project-unix-utility-suite", "zig-out", "bin")


def count(cmd, path):
    with tempfile.NamedTemporaryFile("r") as log:
        subprocess.run(["strace", "-e", "trace=openat,read,write", "-o", log.name] + cmd, stdout=subprocess.DEVNULL, check=True)
        lines = open(log.name).read().split("\n")
    fd = None
    reads = writes = 0
    sizes = set()
    for l in lines:
        m = re.match(r'openat\(.*"' + re.escape(path) + r'".*\) = (\d+)', l)
        if m:
            fd = m.group(1)
        m = re.match(r"read\((\d+), .*, (\d+)\)\s+= (\d+)", l)
        if m and fd is not None and m.group(1) == fd:
            reads += 1
            sizes.add(int(m.group(2)))
        if l.startswith("write(1,"):
            writes += 1
    return reads, sorted(sizes), writes


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as d:
        big = os.path.join(d, "big")
        data = b"".join(b"line %06d\n" % i for i in range(1, 87382))[:1048576]
        open(big, "wb").write(data)
        for label, cmd in (("zcat", [os.path.join(BIN, "zcat"), big]), ("zcat -n", [os.path.join(BIN, "zcat"), "-n", big]),
                           ("cat", ["cat", big])):
            r, sizes, w = count(cmd, big)
            print(f"{label:8s} reads of the file: {r} (request sizes {sizes}), writes to standard output: {w}")
