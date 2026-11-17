#!/usr/bin/env python3
"""check_ch25.py - run the Chapter 25 solutions and compare with the expected results (run `make` in the chapter first)."""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "25-compilers-and-toolchains")
sys.path.insert(0, CH)
import tlrun  # noqa: E402

failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:600])


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=600, **kw)


ZC = tlrun.zc_path()
work = tempfile.mkdtemp(prefix="ch25-")


def count_insns(path, flags=""):
    return sum(1 for l in sh(f"{ZC} {flags} {path}").stdout.split("\n") if re.match(r"^    [a-z]", l))


# ex1: the tree
out = sh(f"{ZC} --ast {HERE}/ex1.tl").stdout
check(out == "main\n  print (and (lt (sub (add 1 (mul 2 3)) 4) 5) (not 0))\n", "ex1: the abstract syntax tree of the precedence program", out)
st, got = tlrun.run(open(f"{HERE}/ex1.tl").read())
check(got == "1\n", "ex1: and it prints 1", got)

# ex2: instruction counts
f0, f1 = count_insns(f"{CH}/tl/fold.tl"), count_insns(f"{CH}/tl/fold.tl", "-O")
b0, b1 = count_insns(f"{CH}/tl/fib.tl"), count_insns(f"{CH}/tl/fib.tl", "-O")
check((f0, f1, b0, b1) == (53, 21, 85, 81), "ex2: instruction counts 53/21 (fold) and 85/81 (fib)", (f0, f1, b0, b1))

# ex3: gcd
st, got = tlrun.run(open(f"{HERE}/ex3_gcd.tl").read())
check(got == "21\n1\n9\n", "ex3: gcd(1071, 462) = 21, gcd(17, 5) = 1, gcd(0, 9) = 9", got)

# ex4: the relocation and its resolved displacement
d = os.path.join(work, "ex4")
os.makedirs(d)
open(f"{d}/one.tl", "w").write("print(7);\n")
sh(f"{ZC} {d}/one.tl > {d}/one.s && llvm-mc -filetype=obj -triple=x86_64-linux-gnu {d}/one.s -o {d}/one.o && ld -o {d}/one {d}/one.o {CH}/zig-out/lib/rt.o")
obj = sh(f"objdump -d -r {d}/one.o").stdout
lnk = sh(f"objdump -d {d}/one").stdout
check("e8 00 00 00 00" in obj and "R_X86_64_PLT32\tzc_print-0x4" in obj, "ex4: the object file has a zeroed call and a PLT32 relocation against zc_print", obj)
check("401013" in lnk and "e8 09 00 00 00" in lnk and "<zc_print>" in lnk and 0x40101c - 0x401013 == 9, "ex4: after linking the call stores 9 = 0x40101c - 0x401013", lnk)

# ex5: archive order
d = os.path.join(work, "ex5")
os.makedirs(d)
sh(f"cp {d}/../ex4/one.o {d}/ && printf '    .intel_syntax noprefix\\n    .text\\n    .globl never_used\\nnever_used:\\n    ret\\n' > {d}/j.s && "
   f"llvm-mc -filetype=obj -triple=x86_64-linux-gnu {d}/j.s -o {d}/j.o && ar rcs {d}/libtl.a {CH}/zig-out/lib/rt.o {d}/j.o")
p1 = sh(f"ld -Map={d}/a.map -o {d}/x1 {d}/libtl.a {d}/one.o")
m1 = open(f"{d}/a.map").read()
check(p1.returncode == 0 and "(_start)" in m1, "ex5: archive first links, because the entry symbol _start pulls rt.o in", (p1.stderr, m1[:200]))
p2 = sh(f"ld -e zc_main -o {d}/x2 {d}/libtl.a {d}/one.o")
check(p2.returncode != 0 and "undefined reference to `zc_print'" in p2.stderr, "ex5: with -e zc_main and the archive first, zc_print is undefined", p2.stderr)
p3 = sh(f"ld -e zc_main -o {d}/x3 {d}/one.o {d}/libtl.a")
check(p3.returncode == 0, "ex5: with the archive last it links", p3.stderr)

# ex6: cross targets
d = os.path.join(work, "ex6")
os.makedirs(d)
res = {}
for t in ["riscv64-linux-musl", "aarch64-linux-musl", "x86_64-windows-gnu"]:
    p = sh(f"zig cc -target {t} {CH}/toolchain/h.c -o {d}/h-{t}")
    res[t] = p.returncode == 0
check(all(res.values()), "ex6: the three cross builds succeed", res)
check("RISC-V" in sh(f"readelf -h {d}/h-riscv64-linux-musl").stdout, "ex6: riscv64 header says RISC-V")
check("AArch64" in sh(f"readelf -h {d}/h-aarch64-linux-musl").stdout, "ex6: aarch64 header says AArch64")
rob = sh(f"llvm-readobj --file-headers {d}/h-x86_64-windows-gnu").stdout
check("IMAGE_FILE_MACHINE_AMD64" in rob, "ex6: the Windows build is a PE file for AMD64", rob[:300])

# challenge: a hex runtime
d = os.path.join(work, "hex")
os.makedirs(d)
p = sh(f"zig build-obj -O ReleaseSmall -target x86_64-linux-none {HERE}/challenge_rt_hex.zig -femit-bin={d}/rt_hex.o --cache-dir {d}/cache", cwd=d)
open(f"{d}/p.tl", "w").write("print(255);\nprint(-1);\nprint(0);\n")
q = sh(f"{ZC} {d}/p.tl > {d}/p.s && llvm-mc -filetype=obj -triple=x86_64-linux-gnu {d}/p.s -o {d}/p.o && ld -o {d}/p {d}/p.o {d}/rt_hex.o && {d}/p")
check(p.returncode == 0 and q.stdout == "0xff\n0xffffffffffffffff\n0x0\n", "challenge: the same compiled program, a hexadecimal runtime", (p.stderr, q.stdout, q.stderr))

# documentation exercise: --gc-sections needs -ffunction-sections
d = os.path.join(work, "doc")
os.makedirs(d)
names = {}
for tag, flag in [("plain", ""), ("fsec", "-ffunction-sections")]:
    sh(f"gcc -O1 -c {flag} {HERE}/doc_gc.c -o {d}/{tag}.o && ld --gc-sections -e used_fn -o {d}/{tag} {d}/{tag}.o")
    names[tag] = [l.split()[-1] for l in sh(f"nm {d}/{tag}").stdout.strip().split("\n")]
check("unused_fn" in names["plain"] and "unused_fn" not in names["fsec"] and "used_fn" in names["fsec"],
      "doc: --gc-sections removes unused_fn only with -ffunction-sections", names)

shutil.rmtree(work, ignore_errors=True)
print("all passed" if not failed else f"{failed} FAILED")
sys.exit(1 if failed else 0)
