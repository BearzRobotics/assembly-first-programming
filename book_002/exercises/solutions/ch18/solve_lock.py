#!/usr/bin/env python3
"""solve_lock.py: invert ((code + 12345) * 2654435761) ^ 0x5bd1e995 == 0x1badf00d modulo 2**32 (the constants of lock.wasm)."""
M = 1 << 32
code = (((0x1BADF00D ^ 0x5BD1E995) * pow(2654435761, -1, M)) - 12345) % M
print(code)
