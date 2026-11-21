#!/usr/bin/env python3
"""check_ch05.py - re-derive the Chapter 5 solutions from the samples (run `make` in the chapter first)."""
import os
import re
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "05-reading-c-and-cpp")
os.chdir(CH)
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.stdout + r.stderr


GH = "../../tools/ghidra.sh"
CLEAN = ["-fno-pie", "-no-pie", "-fcf-protection=none", "-fno-asynchronous-unwind-tables", "-fno-stack-protector"]

# ex1: types from instructions; and the long -> int change
d = run("./show.sh", "out/cdemo_o0", "widths")
check("movsx  edx,BYTE PTR" in d and "movzx  eax,BYTE PTR" in d and "movsx  eax,WORD PTR" in d and "QWORD PTR [rbp-0x18],r8" in d and "add    eax,edx" in d,
      "ex1: char (movsx), uchar (movzx), short (movsx), unsigned (shr), and r8 stored whole but added as 32 bits")
tmp = tempfile.mkdtemp(prefix="ch05-ex1-")
src = open("samples/cdemo.c").read().replace("unsigned u, long l)", "unsigned u, int l)")
open(tmp + "/c.c", "w").write(src)
run("gcc", "-O0", *CLEAN, "-o", tmp + "/c", tmp + "/c.c")
g = run(GH, tmp + "/c", "decompile", "widths")
check("int param_5" in g, "ex1: with `int l` the decompiler's output is the same: the machine code did not change meaning")
# ex2: the structure
check(all(s in run(GH, "out/cdemo_o0", "decompile", "field") for s in ("(param_1 + 4)", "(param_1 + 8)", "(param_1 + 0xd)")), "ex2: field reads 4 (int), 8 (ushort), 0xd (char)")
# ex3: jump table
elf = open("out/cdemo_o1", "rb").read()
sec = run("readelf", "-S", "-W", "out/cdemo_o1")
m = re.search(r"\.rodata\s+PROGBITS\s+([0-9a-f]+)\s+([0-9a-f]+)", sec)
va, off = int(m.group(1), 16), int(m.group(2), 16)
tab = struct.unpack("<5Q", elf[off + 0x402008 - va: off + 0x402008 - va + 40])
d = run("./show.sh", "out/cdemo_o1", "pick")
check(tab[2] == 0x401209 and re.search(r"401209:\s+mov\s+eax,0x23\n\s+40120e:\s+ret", d) is not None, "ex3: pick(2) jumps to 0x401209 which returns 0x23 = 35")
# ex4: the vtable
nm = run("nm", "out/shapes")
vt = int(re.search(r"([0-9a-f]+) V _ZTV6Circle", nm).group(1), 16)
elf = open("out/shapes", "rb").read()
sec = run("readelf", "-S", "-W", "out/shapes")
m = re.search(r"\.rodata\s+PROGBITS\s+([0-9a-f]+)\s+([0-9a-f]+)", sec)
va, off = int(m.group(1), 16), int(m.group(2), 16)
w = struct.unpack("<5Q", elf[off + vt - va: off + vt - va + 40])
dtor1 = int(re.search(r"([0-9a-f]+) W _ZN6CircleD1Ev", nm).group(1), 16)
dtor0 = int(re.search(r"([0-9a-f]+) W _ZN6CircleD0Ev", nm).group(1), 16)
check(vt + 0x10 == 0x402068 and w[2] == dtor1 and w[3] == dtor0 and w[4] == 0x4013ca, "ex4: the vptr is _ZTV6Circle+0x10; slots: complete dtor, deleting dtor, area")
# ex5: mangled names
check(run("c++filt", "_ZN6Circle5scaleEd").strip() == "Circle::scale(double)", "ex5: _ZN6Circle5scaleEd is Circle::scale(double)")
# ex6: long array
tmp = tempfile.mkdtemp(prefix="ch05-ex6-")
open(tmp + "/c.c", "w").write("__attribute__((noinline)) long total(const long *a, int n)\n{\n    long sum = 0;\n    for (int i = 0; i < n; i++)\n        sum += a[i];\n    return sum;\n}\nint main(void) { long v[2] = {1, 2}; return (int)total(v, 2); }\n")
run("gcc", "-O0", *CLEAN, "-o", tmp + "/c", tmp + "/c.c")
g = run(GH, tmp + "/c", "decompile", "total")
check("* 8" in g, "ex6: with a long array the scale is 8")
# challenge: the three functions against models
out = run("out/mystery").splitlines()
h = 5381
for c in b"reverse":
    h = ((h * 33) & (2**64 - 1)) ^ c
sat = lambda a, b: 255 if a + b > 255 else (0 if a + b < 0 else a + b)
check(out == [str(h), str((10 + 20 + 30 + 40) // 4), f"{sat(250, 10)} {sat(-5, 3)} {sat(100, 20)}"], "challenge: hash (djb2-xor), mean brightness, saturating add: the models agree with the program")
fn = run(GH, "out/mystery", "functions")
check(len(re.findall(r"FUN_0040(?:1140|1180|11bf)", fn)) == 3, "challenge: the three functions are at 0x401140, 0x401180, 0x4011bf in the stripped program")
sys.exit(1 if bad else 0)
