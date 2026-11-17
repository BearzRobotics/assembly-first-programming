#!/usr/bin/env python3
"""ddmin.py - delta debugging (Zeller and Hildebrandt's ddmin): shrink a failing input to one that still fails and from which no single
chunk can be removed. The test is "does `./zig-out/bin/crashy` die from a signal on this input?".
    python3 -I ddmin.py INPUTFILE      prints each successful reduction's size, then the minimal input"""
import os
import subprocess
import sys

BIN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "zig-out", "bin", "crashy")
runs = 0


def fails(data):
    global runs
    runs += 1
    p = subprocess.run([BIN], input=data, capture_output=True)
    return p.returncode != 0


def ddmin(data):
    assert fails(data), "the input does not fail"
    n = 2
    while len(data) >= 2:
        size = max(1, len(data) // n)
        chunks = [data[i:i + size] for i in range(0, len(data), size)]
        reduced = False
        for i in range(len(chunks)):
            complement = b"".join(chunks[:i] + chunks[i + 1:])
            if complement and fails(complement):            # removing chunk i keeps the failure: keep the smaller input
                data, n, reduced = complement, max(n - 1, 2), True
                print(f"  down to {len(data)} bytes")
                break
        if not reduced:
            if n >= len(data):
                break
            n = min(len(data), n * 2)
    return data


if __name__ == "__main__":
    original = open(sys.argv[1], "rb").read()
    print(f"original: {len(original)} bytes")
    small = ddmin(original)
    print(f"minimal: {len(small)} bytes: {small!r}")
    print(f"test runs: {runs}")
