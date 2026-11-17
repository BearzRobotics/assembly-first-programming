# Chapter 19, guided exercise 1: predict the offsets (SPOILER)

Input (`ex1-offsets.in`): `a 1 1`, `a 4 4`, `a 3 1`, `a 8 8`, `a 1 16`, `a 16 16`, then `s`. The rule: **start = the cursor rounded UP to a multiple of the alignment; the cursor then moves to start + size.**

| command | cursor before | rounded up to | start (printed) | cursor after |
|---|---|---|---|---|
| `a 1 1` | 0 | 0 | 0 | 1 |
| `a 4 4` | 1 | 4 | 4 | 8 |
| `a 3 1` | 8 | 8 | 8 | 11 |
| `a 8 8` | 11 | 16 | 16 | 24 |
| `a 1 16` | 24 | 32 | 32 | 33 |
| `a 16 16` | 33 | 48 | 48 | 64 |

`s` then prints `used 64 of 4096, peak 64, marks 0`: 64 bytes of cursor for 33 bytes of data, because 31 bytes are alignment padding (3 before the dword, 5 before the 8-byte value, 8 and 15 before the two 16-aligned ones). The checked output is `ex1-offsets.expected`, made by the program and compared by `check_ch19.py`; the offsets above agree with it.

Rounding up to a multiple of a power of two *a* is `(x + a - 1) & ~(a - 1)`: adding `a - 1` carries past the next multiple unless x already is one, and the AND clears the low bits.
