#!/usr/bin/env python3
"""ex6_keygen.py - find 8-letter lowercase keys for selfmod by meeting in the middle.
The payload computes h = h * 31 + c over the key (32-bit, wrapping), so  h = sum(c[i] * 31^(7-i)) mod 2^32  and the program wants h == 0x8f6a7aff.
26^8 keys are too many to try; but the sum splits in two halves of 4 letters (26^4 = 456,976 each): store the first half's contributions in a table,
and for every second half look up what the first half would have to contribute."""
import itertools, string, sys
TARGET, MOD = 0x8f6a7aff, 1 << 32
letters = [ord(c) for c in string.ascii_lowercase]
weights = [pow(31, 7 - i, MOD) for i in range(8)]


def keys(limit=3):
    left = {}
    for c in itertools.product(letters, repeat=4):
        left.setdefault(sum(x * w for x, w in zip(c, weights[:4])) % MOD, []).append(c)
    found = []
    for c in itertools.product(letters, repeat=4):
        need = (TARGET - sum(x * w for x, w in zip(c, weights[4:]))) % MOD
        for l in left.get(need, []):
            found.append(bytes(l + c).decode())
            if len(found) >= limit: return found
    return found


if __name__ == "__main__":
    for k in keys():
        print(k)
