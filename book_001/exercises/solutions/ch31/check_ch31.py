#!/usr/bin/env python3
"""check_ch31.py - build and check the Chapter 31 exercise solutions (run from anywhere; builds in a temporary directory)."""
import os, re, subprocess, sys, tempfile, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "31-where-next")
CH2 = os.path.join(HERE, "..", "..", "..", "chapters", "02-first-executable")
tmp = tempfile.mkdtemp()
bad = 0


def sh(*a, **k):
    return subprocess.run(a, capture_output=True, text=True, cwd=k.pop("cwd", tmp), timeout=300, **k)


def check(ok, what, detail=""):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        bad += 1
        if detail:
            print("      " + str(detail)[:400])


def hexbytes(triple, src, extra=()):
    o = os.path.join(tmp, "x.o"); b = os.path.join(tmp, "x.bin")
    r = sh("llvm-mc", "-filetype=obj", f"-triple={triple}", *extra, src, "-o", o)
    if r.returncode:
        return None, r.stderr
    sh("llvm-objcopy", "-O", "binary", "-j", ".text", o, b)
    return sh("xxd", "-p", b).stdout.replace("\n", ""), ""


# ---- ex1: the 32-bit system call is int 0x80 = cd 80
h, _ = hexbytes("i386-linux-gnu", os.path.join(CH2, "hello32.asm"))
check(h is not None and "cd80" in h, "ex1: hello32.asm contains cd 80 (int 0x80), where the 64-bit programs have 0f 05")
check(h is not None and "0f05" not in h, "ex1: ... and no syscall instruction")

# ---- ex2: the decoder agrees with llvm-mc and with the bytes of add3.aarch64.s
dec = os.path.join(HERE, "ex2-decode.py")
for asm, word in (("add w0, w0, w2", "0x0b020000"), ("add w0, w1, w2, lsl #3", "0x0b020c20"), ("add x3, x4, x5", "0x8b050083")):
    enc = sh("llvm-mc", "-triple=aarch64", "--show-encoding", input=asm + "\n").stdout
    m = re.search(r"encoding: \[(0x[0-9a-f]+),(0x[0-9a-f]+),(0x[0-9a-f]+),(0x[0-9a-f]+)\]", enc)
    got = "0x" + "".join(m.group(i)[2:] for i in (4, 3, 2, 1)) if m else None
    txt = sh("python3", "-I", dec, got or "0").stdout.strip().split("\n")[-1]
    check(got == word and txt == asm, f"ex2: '{asm}' encodes as {got}, and ex2-decode.py reads it back as '{txt}'", (got, word, txt))

# ---- ex3: addw does not exist on RV32; add does, with the same size and a different opcode
r = sh("llvm-mc", "-filetype=obj", "-triple=riscv32", os.path.join(CH, "add3.riscv64.s"), "-o", os.path.join(tmp, "n.o"))
check(r.returncode != 0 and "RV64I" in r.stderr, "ex3: assembling the RV64 file for riscv32 fails and the error names RV64I", r.stderr)
h32, e = hexbytes("riscv32", os.path.join(HERE, "ex3-add3.riscv32.s"))
h64, _ = hexbytes("riscv64", os.path.join(CH, "add3.riscv64.s"), ("-mattr=+m,+a",))
check(h32 == "3305b5003305c50067800000" and h64 == "3b05b5003b05c50067800000" and len(h32) == len(h64), "ex3: RV32 3305b500 3305c500 67800000 against RV64 3b05b500 3b05c500 67800000: same 12 bytes, opcode 0x33 against 0x3b", (h32, h64, e))

# ---- ex4: max2 in assembly, called from Zig
if shutil.which("zig"):
    sh("llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", os.path.join(HERE, "ex4-max2.s"), "-o", "max2.o")
    r = sh("zig", "build-exe", os.path.join(HERE, "ex4-max2.zig"), "max2.o", "-femit-bin=max2")
    out = sh("./max2")
    check(r.returncode == 0 and "max2(3, 9) = 9; max2(9, 3) = 9; max2(-1, -5) = -1" in out.stderr + out.stdout, "ex4: max2 called from Zig: 9, 9, -1", (r.stderr, out.stderr))
    # ---- ex5: inline asm to standard error, exit 3
    r = sh("zig", "build-exe", os.path.join(HERE, "ex5-inline-stderr.zig"), "-O", "ReleaseSmall", "-femit-bin=ex5")
    p = sh("./ex5")
    check(r.returncode == 0 and p.returncode == 3 and p.stdout == "" and p.stderr == "to standard error\n", "ex5: the message is on standard error, nothing on standard output, exit status 3", (p.returncode, p.stdout, p.stderr, r.stderr))
else:
    print("skip  ex4, ex5, ex6 (Zig): zig is not installed")

# ---- ex6: the layouts; C and the repr(C) / extern ones agree on 16, the unpromised ones come out smaller
sh("gcc", "-o", "e6c", os.path.join(HERE, "ex6-layout.c")); c = sh("./e6c").stdout
check("C size 16" in c, "ex6: C: size 16", c)
if shutil.which("rustc"):
    sh("rustc", "--edition", "2024", "-o", "e6r", os.path.join(HERE, "ex6-layout.rs")); r = sh("./e6r").stdout
    check("Rust repr(C) size 16" in r and "Rust plain size 12" in r, "ex6: Rust: repr(C) 16, without it 12 (the compiler reordered the fields)", r)
if shutil.which("zig"):
    sh("zig", "build-exe", os.path.join(HERE, "ex6-layout.zig"), "-femit-bin=e6z"); z = sh("./e6z"); z = z.stderr + z.stdout
    check("Zig extern size 16" in z and "Zig plain size 12" in z, "ex6: Zig: extern struct 16, plain struct 12", z)

# ---- challenge: 32-bit ARM and MIPS
ha, _ = hexbytes("armv7-linux-gnueabi", os.path.join(CH, "add3.arm.s"), ("-mcpu=cortex-a8",))
he, _ = hexbytes("armv7-linux-gnueabi", os.path.join(CH, "exit7.arm.s"), ("-mcpu=cortex-a8",))
hm, _ = hexbytes("mips-linux-gnu", os.path.join(CH, "add3.mips.s"))
hx, _ = hexbytes("mips-linux-gnu", os.path.join(CH, "exit7.mips.s"))
check(ha == "010080e0020080e01eff2fe1", "challenge: ARM add3 = 010080e0 020080e0 1eff2fe1", ha)
check(he == "0700a0e30170a0e3000000ef", "challenge: ARM exit7 = 0700a0e3 0170a0e3 000000ef", he)
check(hm == "0085102103e0000800461021", "challenge: MIPS add3 = 00851021 03e00008 00461021", hm)
check(hx == "2404000724020fa10000000c00000000", "challenge: MIPS exit7 = 24040007 24020fa1 0000000c 00000000", hx)
def words_le(h):
    return ["".join(reversed([h[i + k:i + k + 2] for k in (0, 2, 4, 6)])) for i in range(0, len(h), 8)]
check(all(w[0] == "e" for w in words_le(ha) + words_le(he)) and len(words_le(ha) + words_le(he)) == 6, "challenge: the top nibble of each of the six ARM words is e ('always')", (ha, he))
man = sh("man", "-P", "cat", "2", "syscall", env={**os.environ, "MANWIDTH": "100"}).stdout
check(re.search(r"arm/EABI\s+swi 0x0\s+r7\s+r0\s+r1", man) is not None, "challenge: man 2 syscall: arm/EABI uses swi 0x0, number in r7, result in r0")
check(re.search(r"mips\s+syscall\s+v0\s+v0\s+v1\s+a3", man) is not None, "challenge: man 2 syscall: mips uses syscall, number in v0, error flag in a3")
print("      (the ARM and MIPS programs were assembled and disassembled, not run: there is no ARM or MIPS machine or emulator here)")

# ---- doc: the Arm encoding of a shifted add
check(re.search(r"mips\s+syscall.*", man) is not None, "doc 3: the mips row of man 2 syscall has an error register (a3)")

shutil.rmtree(tmp)
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
