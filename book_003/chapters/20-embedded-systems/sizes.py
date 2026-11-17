#!/usr/bin/env python3
"""sizes.py - how big is the same program for four processors? (llvm-size, Berkeley format: bytes of code+constants, data, bss.)"""
import os, subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
print(f"{'target':<10} {'text':>6} {'data':>6} {'bss':>6}  ran under")
for name, how in (("riscv64", "QEMU virt"), ("riscv32", "built, not run"), ("thumb", "built, not run"), ("avr", "simavr")):
    out = subprocess.run(["llvm-size", os.path.join(HERE, "zig-out", "bin", f"hello-{name}.elf")], capture_output=True, text=True).stdout
    text, data, bss = out.strip().split("\n")[1].split()[:3]
    print(f"{name:<10} {text:>6} {data:>6} {bss:>6}  {how}")
