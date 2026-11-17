#!/usr/bin/env python3
"""check_where.py - Chapter 31's own checks: the six instruction sets' bytes, the programs, and the language checks' output."""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
bad = 0


def check(ok, what, detail=""):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        bad += 1
        if detail:
            print("      " + str(detail)[:400])


def run(*a):
    return subprocess.run(a, capture_output=True, text=True, timeout=120)


EXPECT = {
    "x86_64": ("6", "8d043701d0c3"),
    "riscv64": ("12", "3b05b5003b05c50067800000"),
    "aarch64": ("12", "0000010b0000020bc0035fd6"),
    "avr": ("10", "860f971f840f951f0895"),
    "arm": ("12", "010080e0020080e01eff2fe1"),
    "mips": ("12", "0085102103e0000800461021"),
}
for isa, (n, hx) in EXPECT.items():
    out = run("./isa.sh", isa).stdout.strip()
    check(out == f"{isa}: {n} bytes: {hx}", f"add3 on {isa}: {n} bytes, {hx}", out)

# every disassembly names the return instruction and has the right instruction count
for isa, count in (("x86_64", 3), ("riscv64", 3), ("aarch64", 3), ("avr", 5), ("arm", 3), ("mips", 3)):
    lines = [l for l in run("./isa.sh", isa, "-d").stdout.split("\n")[2:] if l.strip()]
    check(len(lines) == count, f"add3 on {isa} disassembles to {count} instructions", lines)

# the programs
check(run("./callasm").stderr.strip() == "add3(1, 2, 3) = 6; add3(-5, 2, 1) = -2", "Zig calls the assembly add3: 6 and -2")
h = run("llvm-readelf", "-h", "hello.aarch64").stdout
check("AArch64" in h and "Entry point address" in h, "hello.aarch64 is an AArch64 ELF file")
d = run("llvm-objdump", "-d", "hello.aarch64").stdout
check(d.count("svc") == 2 and "#0x40" in d and "#0x5d" in d, "hello.aarch64: two svc, write (64) and exit (93)")
check("MIPS" in run("llvm-readelf", "-h", "exit7.mips").stdout and "ARM" in run("llvm-readelf", "-h", "exit7.arm").stdout, "exit7.arm and exit7.mips are ARM and MIPS ELF files")

# the language checks, run once by the Makefile
t = open("out/langs.txt").read()
check(t.count("inline asm exit status: 7") == 3, "C, Rust and Zig inline-assembly programs print their line and exit with 7")
layout = re.findall(r"^(?:C|Rust|Zig) +size 52: (.*)$", t, re.M)
check(len(layout) == 3 and len(set(layout)) == 1, "the 52-byte record has the same size and offsets in C, Rust and Zig", layout)
for needle in ("Zig ArrayList: len 3", "Zig MultiArrayList", "Zig StringHashMap", "Zig PriorityQueue: pops 10", "Zig ArenaAllocator", "Zig sort.pdq", "Rust Vec: len 3", "Rust HashMap", "Rust BinaryHeap", "Rust BTreeMap", "Rust sort_unstable", "C qsort: 10 20 30"):
    check(needle in t, f"standard library line present: {needle}")
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
