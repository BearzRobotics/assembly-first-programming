#!/usr/bin/env python3
"""check_ch07.py - re-derive the answers to the Chapter 7 exercises (run from anywhere; builds the chapter first)."""
import os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "07-recognizing-compiler-output"))
sys.path.insert(0, CH)
import show
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


subprocess.run(["make", "-s", "-C", CH], check=True, capture_output=True)
tmp = tempfile.mkdtemp()


def run(cmd, **k):
    return subprocess.run(cmd, capture_output=True, text=True, **k)


# ---- ex1 and the challenge: the recovered C against the original, for ALL 2^32 inputs (and random arrays for c2)
harness = r'''
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
int m1(int), m2(int), m3(int), m4(unsigned);
int m1_sol(int), m2_sol(int), m3_sol(int), m4_sol(unsigned);
unsigned c1(unsigned), c1_sol(unsigned), c3(unsigned), c3_sol(unsigned);
int c2(const int *, int), c2_sol(const int *, int);
int main(void) {
    uint64_t bm1 = 0, bm2 = 0, bm3 = 0, bm4 = 0, bc1 = 0;
    for (uint64_t i = 0; i <= 0xffffffffu; i++) {
        unsigned u = (unsigned)i; int s = (int)u;
        bm1 += m1(s) != m1_sol(s); bm2 += m2(s) != m2_sol(s); bm3 += m3(s) != m3_sol(s);
        bm4 += m4(u) != m4_sol(u); bc1 += c1(u) != c1_sol(u);
    }
    uint64_t bc3 = 0, x = 88172645463325252ull;
    unsigned edges[] = {0, 1, 2, 3, 0x80000000u, 0xffffffffu, 0x7fffffffu};
    for (unsigned k = 0; k < sizeof edges / sizeof *edges; k++) bc3 += c3(edges[k]) != c3_sol(edges[k]);
    for (int k = 0; k < (1 << 26); k++) { x ^= x << 13; x ^= x >> 7; x ^= x << 17; unsigned v = (unsigned)x; bc3 += c3(v) != c3_sol(v); }
    uint64_t bc2 = 0;
    for (int k = 0; k < 200000; k++) {
        int a[50]; int n = 1 + (int)(x % 50);
        for (int j = 0; j < n; j++) { x ^= x << 13; x ^= x >> 7; x ^= x << 17; a[j] = (int)(unsigned)x; }
        bc2 += c2(a, n) != c2_sol(a, n);
        x ^= x << 13; x ^= x >> 7; x ^= x << 17;
    }
    printf("%llu %llu %llu %llu %llu %llu %llu\n", (unsigned long long)bm1, (unsigned long long)bm2, (unsigned long long)bm3,
           (unsigned long long)bm4, (unsigned long long)bc1, (unsigned long long)bc2, (unsigned long long)bc3);
    return 0;
}'''
open(tmp + "/h.c", "w").write(harness)
S = os.path.join(CH, "samples")
r = run(["gcc", "-O2", "-o", tmp + "/h", tmp + "/h.c", os.path.join(S, "mystery.c"), os.path.join(S, "challenge.c"),
         os.path.join(HERE, "ex1-mystery-solutions.c"), os.path.join(HERE, "challenge-solutions.c")])
check(r.returncode == 0, "ex1/challenge: the harness builds: " + r.stderr[:200])
out = run([tmp + "/h"], timeout=900).stdout.split()
check(out == ["0"] * 7, f"ex1: m1..m4 agree with the originals on all 2^32 inputs; challenge: c1 on all 2^32, c3 on 2^26 random values and the edges, c2 on 200000 random arrays (differences: {out})")

# ---- ex2: gcc -O0's loop against clang -O2's closed form, linked into one program
for name, build in (("a", "gcc-O0"), ("b", "clang-O2")):
    subprocess.run(["objcopy", f"--keep-global-symbol=sum_to_{name}", "--redefine-sym", f"sum_to=sum_to_{name}", os.path.join(CH, "out", build, "patterns.o"), f"{tmp}/p_{name}.o"], check=True)
open(tmp + "/s.c", "w").write(r'''#include <stdio.h>
int sum_to_a(int), sum_to_b(int);
int helper(int x) { return x; }
int main(void) { long bad = 0, wrap = 0; for (int n = 1; n <= 100000; n++) { bad += sum_to_a(n) != sum_to_b(n); wrap += (long)n * (n - 1) / 2 > 2147483647L; }
  int big[] = {1000000, 5000000, 20000000, 50000000}; for (int k = 0; k < 4; k++) bad += sum_to_a(big[k]) != sum_to_b(big[k]);
  printf("%ld %ld\n", bad, wrap > 0); return 0; }''')
run(["gcc", "-O1", "-no-pie", "-o", tmp + "/s", tmp + "/s.c", tmp + "/p_a.o", tmp + "/p_b.o"], check=True)
out = run([tmp + "/s"]).stdout.split()
check(out == ["0", "1"], "ex2: the -O0 loop and the -O2 closed form agree for n = 1..100,000 and at 1e6, 5e6, 2e7, 5e7, including where the sum exceeds 2^31")
first_wrap = next(n for n in range(1, 10 ** 6) if n * (n - 1) // 2 > 2 ** 31 - 1)
first_prod = next(n for n in range(1, 10 ** 6) if (n - 1) * (n - 2) > 2 ** 31 - 1)
check(first_wrap == 65537 and first_prod == 46343, f"ex2: the sum first exceeds 2^31 at n = {first_wrap}; (n-1)*(n-2) first exceeds it at n = {first_prod} (the answer file says 65537 and 46343)")

# ---- ex3: stack protector counts
def canary_functions(flag):
    subprocess.run(["gcc", "-O2", "-fno-pie", flag, "-fcf-protection=none", "-fno-asynchronous-unwind-tables", "-c", "-o", tmp + "/ssp.o", os.path.join(S, "patterns.c")], check=True)
    funcs = [l.split()[2] for l in run(["nm", tmp + "/ssp.o"]).stdout.splitlines() if len(l.split()) == 3 and l.split()[1] == "T"]
    return funcs, [f for f in funcs if any("fs:0x28" in l for l in show.body(f, "x", obj=tmp + "/ssp.o"))]
funcs, strong = canary_functions("-fstack-protector-strong")
_, allf = canary_functions("-fstack-protector-all")
check(len(funcs) == 24 and strong == ["readline"] and len(allf) == 24, f"ex3: -strong protects {strong} of {len(funcs)} functions; -all protects {len(allf)}")

# ---- ex4: the switch experiment
exp = subprocess.run([sys.executable, os.path.join(HERE, "ex4-switch-experiment.py")], capture_output=True, text=True).stdout
want = ["table lookup of constants"] * 4 + ["jump table (indirect jmp)"] * 2 + ["5 comparisons, no table"]
got = [re.sub(r"^.{26} ", "", l) for l in exp.splitlines()]
check(got == want, "ex4: the seven variants are table, table, table, table, jump table, jump table, five comparisons")

# ---- ex5: seven arguments
subprocess.run(["clang", "--target=x86_64-pc-windows-msvc", "-O2", "-c", "-o", tmp + "/c7.o", os.path.join(HERE, "ex5-call7.c")], check=True)
c7 = [l.strip() for l in show.body("call7", "x", obj=tmp + "/c7.o")]
check(c7[0] == "sub rsp,0x38" and "mov DWORD PTR [rsp+0x20],0x5" in c7 and "mov DWORD PTR [rsp+0x28],0x6" in c7 and "mov DWORD PTR [rsp+0x30],0x7" in c7 and "mov r9d,0x4" in c7,
      "ex5: call7 uses sub rsp,0x38 and stores arguments 5, 6, 7 at [rsp+0x20], [rsp+0x28], [rsp+0x30]")

# ---- ex6: the table in .rodata holds the addresses of add, sub, mul
exe = os.path.join(CH, "exe", "gcc-O2", "lv")
nm = {l.split()[2]: int(l.split()[0], 16) for l in run(["nm", exe]).stdout.splitlines() if len(l.split()) == 3}
ops = [l.split() for l in run(["nm", exe]).stdout.splitlines() if l.split()[-1] == "ops.0"][0]
addr = int(ops[0], 16)
data = run(["objdump", "-s", "--start-address", hex(addr), "--stop-address", hex(addr + 24), exe]).stdout
raw = bytes.fromhex("".join(re.findall(r"^ [0-9a-f]+ ((?:[0-9a-f]{8} ?){1,4})", data, re.M)).replace(" ", ""))
vals = [int.from_bytes(raw[i:i + 8], "little") for i in range(0, 24, 8)]
check(vals == [nm["add"], nm["sub"], nm["mul"]], "ex6: the three eight-byte entries of ops.0 are the addresses of add, sub, mul")
dec = run([os.path.join(CH, "..", "..", "tools", "ghidra.sh"), exe, "decompile", "apply"]).stdout
check("(*(code *)(&ops_0)[param_1])(param_2,param_3)" in dec and "Treating indirect jump as call" in dec, "ex6: Ghidra shows apply as an indirect call through ops_0, with the jump-table warning")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
