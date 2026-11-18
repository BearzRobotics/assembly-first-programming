#!/usr/bin/env python3
"""probe_demo.py - the walk of a lookup, slot by slot, in the table of §17.4 (the model of words.asm, so the same slots).

Prints, for three lookups, which slots are read, where the stored hash rules a slot out without reading any key bytes,
and where a key is compared. Run:  python3 -I probe_demo.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from model_words import Index, fnv1a   # noqa: E402

KEYS = ["pear", "apple", "plum", "fig", "kiwi", "date", "berry", "grape"]
idx = Index()
for row, k in enumerate(KEYS):
    idx.insert(fnv1a(k.encode()), row)


def find(word):
    h = fnv1a(word.encode())
    mask = len(idx.slots) - 1
    i = h & mask
    print(f'find "{word}": hash {h:08x}, home slot {i}')
    read = compared = 0
    while True:
        read += 1
        s = idx.slots[i]
        if s is None:
            print(f"  slot {i:2d}: empty: not here")
            break
        if s[0] != h:
            print(f"  slot {i:2d}: stored hash {s[0]:08x} differs: no key is read")
        else:
            compared += 1
            same = KEYS[s[1]] == word
            print(f'  slot {i:2d}: stored hash matches: read row {s[1]} ("{KEYS[s[1]]}"): {"equal, found" if same else "different"}')
            if same:
                break
        i = (i + 1) & mask
    print(f"  {read} slots read, {compared} keys compared")


for w in ("plum", "date", "lemon"):
    find(w)
