#!/usr/bin/env python3
"""magic.py: why `imul rax, 0xcccccccd; shr rax, 35` is `x / 10` for every 32-bit unsigned x (the compiler's multiply-by-reciprocal)."""
import random
M, S = 0xCCCCCCCD, 35
assert M == -(-(1 << S) // 10), "0xcccccccd is ceil(2**35 / 10)"
vals = [0, 1, 9, 10, 11, 99, 100, 12345, 0x7FFFFFFF, 0x80000000, 0xFFFFFFF9, 0xFFFFFFFF]
r = random.Random(5)
vals += [r.randrange(1 << 32) for _ in range(2_000_000)]
bad = [x for x in vals if (x * M) >> S != x // 10]
print(f"0x{M:x} = ceil(2^{S} / 10)")
print(f"x*M >> {S} equals x // 10 for {len(vals)} values (edges and random): {'all' if not bad else len(bad)} agree")
