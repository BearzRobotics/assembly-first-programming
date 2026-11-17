#!/usr/bin/env python3
"""party_test.py - the model for party_test.asm: the same 19 characters in plain Python, the same bulk operations."""
import subprocess
import sys

N = 19
chars = []
for i in range(N):
    xp = i * 100000 + 7
    hp_max = 65535 - i * 3000
    hp_cur = 0 if i % 5 == 0 else (i * 7919) & 0xFFFF
    chars.append([xp, hp_max, hp_cur])
want = [f"total xp {sum(c[0] for c in chars) & 0xFFFFFFFF}"]
def hp(): return f"hp {sum(c[2] for c in chars)}/{sum(c[1] for c in chars)}"
want += [hp(), "round-trip ok"]
for c in chars:
    if c[2] < c[1]: c[2] += 1          # unsigned compare: some characters have hp_cur ABOVE hp_max and must not change
want += ["after heal " + hp()]
for k in (1, 2, 3):
    for c in chars:
        c[2] = max(c[2] - 1, 0)
    want.append(f"after hurt x{k}: " + hp())
got = subprocess.run(["./party_test"], capture_output=True, text=True, timeout=20).stdout.strip().split("\n")
if got == want:
    print(f"pass  party_test: {len(want)} lines equal the model (19 characters, hit points up to 65535)")
else:
    print("FAIL  party_test")
    for g, w in zip(got, want):
        print(("  ok   " if g == w else "  DIFF ") + f"got {g!r} want {w!r}")
    sys.exit(1)
