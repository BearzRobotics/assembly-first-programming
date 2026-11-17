#!/usr/bin/env python3
"""check_ch24.py - run the Chapter 24 exercise solutions and check the claims made about them."""
import os, re, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "24-linking")
tmp = tempfile.mkdtemp()
bad = 0
def sh(*a, **k):
    return subprocess.run(a, capture_output=True, text=True, cwd=tmp, **k)
def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok
def asm(src, out):
    r = subprocess.run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-g", src, "-o", os.path.join(tmp, out)], capture_output=True, text=True)
    assert r.returncode == 0, r.stderr

# ex1: .globl on an .equ constant is exported as an ABSOLUTE symbol
g = open(os.path.join(CH, "greet.asm")).read().replace(".globl greeting_count\n", ".globl greeting_count\n.globl greeting_len\n")
open(os.path.join(tmp, "greet.asm"), "w").write(g)
asm(os.path.join(tmp, "greet.asm"), "greet.o")
nm = sh("nm", "greet.o").stdout
check(re.search(r"^0000000000000019 A greeting_len$", nm, re.M) is not None, "ex1: greeting_len is exported as an absolute (A) symbol with value 0x19")
check(re.search(r"\sD greeting_count$", nm, re.M) is not None, "ex1: greeting_count is a global data (D) symbol")

# ex4: entry point named begin
asm(os.path.join(HERE, "ex4-entry-begin.asm"), "ex4.o")
sh("ld", "-e", "begin", "-o", "ex4", "ex4.o")
entry = re.search(r"Entry point address:\s+(0x[0-9a-f]+)", sh("readelf", "-h", "ex4").stdout).group(1)
begin = re.search(r"^([0-9a-f]+) T begin$", sh("nm", "ex4").stdout, re.M).group(1)
check(int(entry, 16) == int(begin, 16), f"ex4: readelf's entry point {entry} equals nm's begin {begin}")
check(subprocess.run([os.path.join(tmp, "ex4")]).returncode == 3, "ex4: the program runs and exits 3")

# ex5: strip
asm(os.path.join(CH, "main.asm"), "main.o"); asm(os.path.join(CH, "greet.asm"), "g0.o")
sh("ld", "-o", "greeter", "main.o", "g0.o"); shutil.copy(os.path.join(tmp, "greeter"), os.path.join(tmp, "g2")); sh("strip", "g2")
check(os.path.getsize(os.path.join(tmp, "g2")) < os.path.getsize(os.path.join(tmp, "greeter")), "ex5: the stripped copy is smaller")
check("no symbols" in sh("nm", "g2").stderr + sh("nm", "g2").stdout, "ex5: nm says there are no symbols")
a, b = (subprocess.run([os.path.join(tmp, x)], capture_output=True, text=True) for x in ("greeter", "g2"))
check((a.stdout, a.returncode) == (b.stdout, b.returncode) == ("Hello from another file!\n" * 2, 2), "ex5: the stripped program behaves identically (two greetings, exit 2)")

# ex6: static vs dynamic
src = os.path.join(HERE, "ex6-static-vs-dynamic.c")
r1 = sh("gcc", "-o", "dyn", src); r2 = sh("gcc", "-static", "-o", "sta", src)
if r1.returncode or r2.returncode:
    check(False, "ex6: gcc could not build (is gcc installed?)")
else:
    d, s = (os.path.getsize(os.path.join(tmp, x)) for x in ("dyn", "sta"))
    check(s > 10 * d, f"ex6: the static executable ({s} bytes) is more than ten times the dynamic one ({d} bytes)")
    check("libc.so" in sh("ldd", "dyn").stdout and "not a dynamic executable" in sh("ldd", "sta").stdout + sh("ldd", "sta").stderr, "ex6: ldd lists libc for the dynamic one, 'not a dynamic executable' for the static one")
    check(subprocess.run([os.path.join(tmp, "dyn")], capture_output=True).returncode == 7 == subprocess.run([os.path.join(tmp, "sta")], capture_output=True).returncode, "ex6: both exit 7")
shutil.rmtree(tmp)
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
