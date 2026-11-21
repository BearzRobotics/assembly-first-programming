#!/usr/bin/env python3
"""callback_arg.py BINARY IMPORT REG - which function address is passed to IMPORT in register REG?

A function that is only ever called through a pointer has no call instruction aimed at it, so a call-graph tool never reaches it
(Chapter 8 §8.7). But the pointer had to be *passed* somewhere, and that is visible: just before `call qsort@plt` the compiler wrote
`lea rcx, [rip + ...]`, because the comparison function is qsort's fourth argument (rcx; the System V order is rdi, rsi, rdx, rcx,
r8, r9: Book 1, Appendix C). This script finds each `call IMPORT@plt`, looks back up to 12 instructions for the last `lea REG,[rip+X]`
and prints the target X. It reads the disassembly of a PIE program (x86-64, Intel syntax).
"""
import re
import subprocess
import sys

binary, imp, reg = sys.argv[1], sys.argv[2], sys.argv[3]
text = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", binary], capture_output=True, text=True).stdout
window = []
for line in text.splitlines():
    m = re.match(r"\s+([0-9a-f]+):\s+(\w+)\s*(.*)", line)
    if not m:
        continue
    addr, op, args = m.groups()
    if op == "call" and re.search(rf"<{re.escape(imp)}@plt", args):
        for prev_addr, prev_op, prev_args in reversed(window[-12:]):
            lea = re.match(rf"{reg},\[rip\+[^\]]+\]\s+# ([0-9a-f]+)", prev_args) if prev_op == "lea" else None
            if lea:
                print(f"call to {imp} at 0x{addr}: {reg} was set at 0x{prev_addr} to the address 0x{lea.group(1)}")
                break
        else:
            print(f"call to {imp} at 0x{addr}: no 'lea {reg}' in the 12 instructions before it")
    window.append((addr, op, args))
