#!/usr/bin/env python3
"""solve_gate.py: the lowercase codes accepted by gate.pyc, found from the constants in its bytecode (7, 12, 3, 9, 14, 1; 17, 31, 251, 16), not from the source."""
import string

T = (7, 12, 3, 9, 14, 1)


def go(prefix, acc):
    i = len(prefix)
    if i == len(T):
        yield prefix
        return
    for c in string.ascii_lowercase:
        a = (acc * 31 + ord(c)) % 251
        if a % 16 == T[i]:
            yield from go(prefix + c, a)


print(" ".join(go("", 17)))
