#!/usr/bin/env python3
"""curlkey.py - the answer key for the case study (curl 8.23.0). Importable, and usable from the shell:

    python3 curlkey.py 0x62a1d 0x1553e0        what function contains each address?  (file addresses, or Ghidra's: +0x100000)

The `sym` build (-O2 -g) and the `stripped` build (-O2, linked with -s) contain exactly the same machine code at the same
addresses, so `nm` on the first names the functions of the second. Three address spaces meet in this book, and mixing them up
is a classic mistake:
    file address   what nm, objdump and readelf print (the stripped binary's own, PIE: starts near 0)
    Ghidra address file address + 0x100000 (Ghidra's image base for a PIE program)
    gdb address    file address + 0x555555554000 (where the kernel puts a PIE program when gdb switches ASLR off)"""
import bisect, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "case-study", "out")
SYM = os.path.join(OUT, "sym", "src", "curl")
STRIPPED = os.path.join(OUT, "stripped", "src", "curl")
O0 = os.path.join(OUT, "o0", "src", "curl")
GHIDRA_BASE = 0x100000
GDB_BASE = 0x555555554000

_cache = {}


def text_symbols(path=SYM):
    """Every function-like symbol of the symbol build: a sorted list of (address, size, name)."""
    if path in _cache:
        return _cache[path]
    out = subprocess.run(["nm", "-S", "-n", "--defined-only", path], capture_output=True, text=True, check=True).stdout
    syms = []
    for line in out.splitlines():
        p = line.split()
        if len(p) == 4 and p[2] in "tTwW":
            syms.append((int(p[0], 16), int(p[1], 16), p[3]))
        elif len(p) == 3 and p[1] in "tTwW":                # a function symbol with no size (the C runtime's start-up code)
            syms.append((int(p[0], 16), 0, p[2]))
    _cache[path] = syms
    return syms


def data_symbols(path=SYM):
    out = subprocess.run(["nm", "-S", "-n", "--defined-only", path], capture_output=True, text=True, check=True).stdout
    return [(int(p[0], 16), int(p[1], 16), p[3]) for p in (l.split() for l in out.splitlines())
            if len(p) == 4 and p[2] in "dDrRbB"]


def by_name(name, path=SYM):
    for a, s, n in text_symbols(path) + data_symbols(path):
        if n == name:
            return a, s
    raise KeyError(name)


def func_at(addr, path=SYM):
    """(name, start, offset) of the function that contains the file address addr, or None."""
    syms = text_symbols(path)
    i = bisect.bisect_right([a for a, _, _ in syms], addr) - 1
    if i < 0:
        return None
    a, s, n = syms[i]
    return (n, a, addr - a) if addr < a + max(s, 1) else None


def to_file(addr):
    """Accept a file, Ghidra or gdb address and return the file address."""
    if addr >= GDB_BASE:
        return addr - GDB_BASE
    if addr >= GHIDRA_BASE:
        return addr - GHIDRA_BASE
    return addr


if __name__ == "__main__":
    for arg in sys.argv[1:]:
        a = to_file(int(arg, 0))
        f = func_at(a)
        print(f"{arg}: file {a:#x}  " + (f"{f[0]} + {f[2]:#x}  (starts at {f[1]:#x})" if f else "no function"))
