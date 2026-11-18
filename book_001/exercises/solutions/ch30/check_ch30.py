#!/usr/bin/env python3
"""check_ch30.py - build and run every Chapter 30 exercise solution on QEMU's RISC-V "virt" machine and check the results.
Run from anywhere:  python3 -I exercises/solutions/ch30/check_ch30.py"""
import os, random, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from run_qemu import build, run, CH30
tmp = tempfile.mkdtemp()
bad = 0
def check(ok, what, extra=""):
    global bad
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + extra)); bad += not ok
def B(src, **k): return build(os.path.join(HERE, src), where=tmp, **k)

# ex1
rc, out = run(B("ex1-hello-three.S"))
check(rc == 0 and out == "Hello again from RISC-V!\n" * 3, "ex1: the greeting three times, then power off", repr(out))

# ex2: random lines against Python's swapcase for ASCII
random.seed(30)
alphabet = "abcXYZ019 ,.!?-_"
lines = ["".join(random.choice(alphabet) for _ in range(random.randint(1, 40))) for _ in range(30)]
lines = [l for l in lines if l.strip() and not l.startswith(" ") and l != "quit"]
rc, out = run(B("ex2-echo-flip.S"), "\n".join(lines) + "\nquit\n")
want = "".join(f"{l}\n{l.swapcase()}\n" for l in lines) + "quit\n"
check(rc == 0 and out == want, f"ex2: {len(lines)} random lines come back with the case flipped", out[:200])

# ex3: two readings of mtime
res = {}
for n in (1000, 2000000):
    rc, out = run(B("ex3-mtime-delta.S", name=f"ex3_{n}", defsyms=[f"N={n}"]))
    m = re.fullmatch(r"delta = (\d+) ticks of 100 ns\n", out)
    res[n] = int(m.group(1)) if m else None
check(all(v is not None and v > 0 for v in res.values()), "ex3: the delta is a positive number of ticks", str(res))
check(res[1000] is not None and res[2000000] is not None and res[2000000] > 20 * res[1000], f"ex3: 2000 times the work takes much longer ({res[1000]} vs {res[2000000]} ticks)")

# ex4
rc, out = run(B("ex4-checksum.S"))
check(out == "sum = 500, as one byte = 244\n" and sum(b"Hello") == 500 and 500 % 256 == 244, "ex4: the checksum of Hello is 500, or 244 as one byte", repr(out))

# ex5: sum, with the other commands of cmd.S unchanged
elf = B("ex5-cmd-sum.S")
cases = [(random.randint(0, 10**8), random.randint(0, 10**8)) for _ in range(25)]
text = "".join(f"sum {a} {b}\n" for a, b in cases) + "sum 5\nsum x 4\nmod 12\nquit\n"
rc, out = run(elf, text)
got = re.findall(r"> sum \d+ \d+\n(\d+)\n", out)
check(got == [str(a + b) for a, b in cases], "ex5: 25 random sums are right", out[:300])
check(out.count("sum needs two whole numbers.") == 2, "ex5: a missing and a non-numeric argument are both refused")
check("> mod 12\nModifier: 0\n" in out, "ex5: the old commands still work")

# ex6
def asm_of(arch, src):
    return subprocess.run(["clang", f"--target=riscv{arch}", f"-march=rv{arch}im", "-O1", "-S", "-o", "-", "-x", "c", "-"], input=src, capture_output=True, text=True).stdout
src = "long long mul64(long long a, long long b) { return a * b; }\nlong long big(void) { return 0x123456789LL; }\n"
a32, a64 = asm_of("32", src), asm_of("64", src)
check("mulhu" in a32 and "mulhu" not in a64, "ex6: a 64-bit multiply needs mulhu on RV32 and a single mul on RV64")
body64 = a64.split("mul64:")[1].split("big:")[0]
check(len(re.findall(r"^\s+(?:mul|ret)\b", body64, re.M)) == 2, "ex6: mul64 on RV64 is mul and ret")

# challenge: the calculator against a model
def trunc_div(a, b):
    q = abs(a) // abs(b)
    return q if (a < 0) == (b < 0) else -q
def model(line):
    p = line.split(" ")
    if len(p) != 3: return "Bad input."
    try:
        a, b = int(p[0]), int(p[2])
    except ValueError: return "Bad input."
    if not re.fullmatch(r"-?\d{1,18}", p[0]) or not re.fullmatch(r"-?\d{1,18}", p[2]) or p[1] not in "+-*/%" or len(p[1]) != 1: return "Bad input."
    if p[1] == "+": return str(a + b)
    if p[1] == "-": return str(a - b)
    if p[1] == "*": return str(a * b)
    if b == 0: return "Divide by zero."
    q = trunc_div(a, b)
    return str(q) if p[1] == "/" else str(a - q * b)
calc = B("challenge-calc.S")
tests = []
for _ in range(120):
    a, b = random.randint(-10**9, 10**9), random.randint(-10**9, 10**9)
    if random.random() < 0.1: b = 0
    tests.append(f"{a} {random.choice('+-*/%')} {b}")
tests += ["1 +2", "foo", "7 ^ 2", "3 + ", "", "12", "5 / 0", "5 % 0", "-0 + 0", "9223372036854775807 + 0"[:0] or "999999999999999999 + 1", "1 + 1 1"]
tests = [t for t in tests if t != ""]
rc, out = run(calc, "\n".join(tests) + "\nquit\n", timeout=30)
got = re.findall(r"calc> .*\n(.*)\n", out)
want = [model(t) for t in tests]
check(rc == 0 and got == want, f"challenge: {len(tests)} lines against a Python model (division by zero is refused, / and % truncate toward zero)",
      "\n".join(f"{t!r}: got {g!r} want {w!r}" for t, g, w in zip(tests, got, want) if g != w)[:600])

# documentation exercise
rc, out = run(B("ex1-hello-three.S"))  # (a build to have llvm-mc warm)
enc = subprocess.run(["llvm-mc", "-triple=riscv64", "--show-encoding"], input="addi a0, a0, 1\n", capture_output=True, text=True).stdout
check("0x13,0x05,0x15,0x00" in enc.replace(" ", ""), "doc 1: addi a0, a0, 1 is the word 0x00150513")
word = 0x00150513
check((word & 0x7f, (word >> 12) & 7, (word >> 7) & 31, (word >> 15) & 31, word >> 20) == (0x13, 0, 10, 10, 1), "doc 1: opcode 0x13, funct3 0, rd = rs1 = 10, imm = 1")
fn = subprocess.run(["clang", "--target=riscv64", "-march=rv64im", "-O1", "-S", "-o", "-", "-x", "c", "-"], input="int g(int);\nint f(int a) { return g(a) + a; }\n", capture_output=True, text=True).stdout
check(re.search(r"sd\s+ra,", fn) and re.search(r"sd\s+s0,", fn), "doc 2: a function that calls another saves ra and s0")
check(bytes.fromhex("53525354") == b"SRST" and bytes.fromhex("4442434e") == b"DBCN", "doc 3: the SBI extension numbers 0x53525354 and 0x4442434E are the ASCII text SRST and DBCN")
dt = subprocess.run([sys.executable, "-I", os.path.join(CH30, "dtb.py")], capture_output=True, text=True).stdout
check(all(re.search(p, dt) for p in (r"0x0000100000\s+0x1000\s+test@100000", r"0x0002000000\s+0x10000\s+clint@2000000", r"0x0010000000\s+0x100\s+serial@10000000", r"0x0080000000\s+0x8000000\s+memory@80000000")), "doc 4: the virt memory map has the test finisher, CLINT, UART and RAM where the answers say", dt)
cmd = build(os.path.join(CH30, "cmd.S"), where=tmp)
rc, out = run(cmd, "peek 10000005\nquit\n", delay=0.4)
check("> peek 10000005\n0x60\n" in out, "doc 5: an idle UART's line status register reads 0x60", out)
rc, out = run(cmd, "peek 10000005\npeek 10000005\nquit\n")
check("0x61" in out, "doc 5: with input already waiting, bit 0 (data ready) is set: 0x61", out)
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
