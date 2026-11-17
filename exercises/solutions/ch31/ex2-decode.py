#!/usr/bin/env python3
"""Chapter 31, exercise 2: decode an AArch64 ADD (shifted register) word, field by field, and check it against llvm-mc.
Layout (Arm Architecture Reference Manual, 'ADD (shifted register)'), bit 31 down to 0:
   sf(1)  0 0 0 1 0 1 1 (7: op=0, S=0, 01011)  shift(2)  0(1)  Rm(5)  imm6(6)  Rn(5)  Rd(5)
Usage: ex2-decode.py 0x0b020000 | ex2-decode.py          (no argument: decode the second instruction of add3.aarch64.s)"""
import sys

def decode(word):
    f = {
        "sf": word >> 31 & 1,
        "fixed": word >> 24 & 0x7F,        # must be 0b0001011 for ADD/ADDS/SUB/SUBS shifted-register with op and S ignored: see below
        "shift": word >> 22 & 3,
        "zero": word >> 21 & 1,
        "Rm": word >> 16 & 31,
        "imm6": word >> 10 & 63,
        "Rn": word >> 5 & 31,
        "Rd": word & 31,
    }
    if f["fixed"] != 0b0001011 or f["zero"] != 0:
        return None
    return f

def text(f):
    r = "w" if f["sf"] == 0 else "x"
    s = f"add {r}{f['Rd']}, {r}{f['Rn']}, {r}{f['Rm']}"
    if f["imm6"] or f["shift"]:
        s += ", " + ["lsl", "lsr", "asr", "(reserved)"][f["shift"]] + f" #{f['imm6']}"
    return s

if __name__ == "__main__":
    word = int(sys.argv[1], 0) if len(sys.argv) > 1 else 0x0b020000
    f = decode(word)
    print(f"word 0x{word:08x}: " + (", ".join(f"{k}={v}" for k, v in f.items()) if f else "not an ADD (shifted register)"))
    if f:
        print(text(f))
