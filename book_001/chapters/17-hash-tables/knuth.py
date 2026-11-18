#!/usr/bin/env python3
"""knuth.py - the textbook cost of linear probing, for the table in §17.5 (D. Knuth, The Art of Computer Programming vol. 3, 6.4).

With load factor a (the fraction of slots in use), and hashes that behave like random numbers, a lookup reads on average
    successful:    (1 + 1 / (1 - a)) / 2        slots
    unsuccessful:  (1 + 1 / (1 - a)^2) / 2      slots
Run:  python3 -I knuth.py
"""
print("load   key found   key missing    (slots read, on average)")
for pct in (25, 50, 75, 90):
    a = pct / 100
    print(f"{pct:3d}%   {(1 + 1 / (1 - a)) / 2:8.2f}   {(1 + 1 / (1 - a) ** 2) / 2:11.2f}")
a = 1000 / 2048
print(f"1000 keys in 2048 slots: load {a * 100:.1f}%, a hit reads {(1 + 1 / (1 - a)) / 2:.2f} slots, so {(1 + 1 / (1 - a)) / 2 - 1:.2f} beyond the home slot")
