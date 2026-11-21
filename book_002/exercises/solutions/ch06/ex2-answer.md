# Chapter 6, exercise 2 - strings to functions

For the four string literals that the program prints, `ReXrefs` on the string's address (`0x402004`, `0x402013`, `0x402026`, `0x402040`) says:

| string | address | used in |
|---|---|---|
| `Account frozen` | 0x402004 | `FUN_004011cd` (`apply_fee`), at 0x4011fe |
| `Insufficient funds` | 0x402013 | `FUN_004011cd` (`apply_fee`), at 0x40120f |
| `%u: no such account\n` | 0x402026 | `FUN_00401220` (`main`) |
| `%s (%08x): fee %d, balance %d\n` | 0x402040 | `FUN_00401220` (`main`), at 0x401272 |

The check against the source: `check_ch06.py` finds each literal in the body of the C function that Ghidra named, and nothing else. So the function that prints "Account frozen" and "Insufficient funds" is the one that decides whether a fee can be taken, and the one that prints the other two is the driver.
