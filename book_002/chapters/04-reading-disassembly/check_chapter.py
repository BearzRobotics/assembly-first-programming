#!/usr/bin/env python3
"""check_chapter.py - the tests of Chapter 4 itself (run `make` first): the lab programs, the annotated listings, the helper scripts."""
import glob
import os
import random
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True).stdout


# 1. the lab program prints the same at every optimization level
want = ["sum_to(10) = 55", "max3(4, 9, 2) = 9", "classify(-5) = -1", "scale(6) = 67", "day_name(2) = Wed", 'count_char("banana", \'a\') = 3']
for b in ("out/funcs_o0", "out/funcs_o1", "out/funcs_default", "out/funcs_default_o1", "out/funcs_o1_stripped"):
    check(run(b).splitlines() == want, f"{b} prints the six expected lines")


# 2. each annotated listing is the real disassembly (instructions only; comments are ours)
def norm(instr):
    instr = re.sub(r"<[^>]*>", "", instr)
    return " ".join(instr.split())


def real(binary, func):
    out = run("./show.sh", binary, func).splitlines()[1:]
    res = []
    for line in out:
        m = re.match(r"\s+([0-9a-f]+):\s+(.*)", line)
        if m:
            res.append((m.group(1), norm(m.group(2))))
    return res


for ann, binary, func in (("annotated/sum_to_O0.txt", "out/funcs_o0", "sum_to"), ("annotated/count_char_O1.txt", "out/funcs_o1", "count_char")):
    mine = []
    for line in open(ann).read().splitlines()[1:]:
        m = re.match(r"\s+([0-9a-f]+):\s+(.*?)\s*(?:;.*)?$", line)
        mine.append((m.group(1), norm(m.group(2))))
    check(mine == real(binary, func), f"{ann}: all {len(mine)} instructions and addresses match the disassembly of {func}")

# 3. findmain.py against nm, on the stripped and the PIE program
for stripped, unstripped in (("out/funcs_o1_stripped", "out/funcs_o1"), ("out/funcs_default", "out/funcs_default")):
    nm = re.search(r"^([0-9a-f]+) T main$", run("nm", unstripped), re.M).group(1)
    fm = re.search(r"main is at (0x[0-9a-f]+)", run(sys.executable, "-I", "findmain.py", stripped)).group(1)
    check(int(nm, 16) == int(fm, 16), f"findmain.py {stripped}: {fm} equals nm's main {nm}")
nm = run("nm", "out/funcs_o1_stripped")
check(nm == "", "the stripped program has no symbols for nm (nothing on stdout)")

# 4. the jump table of day_name at -O1: case i goes to code that returns the i-th day
sec = [l for l in run("readelf", "-SW", "out/funcs_o1").splitlines() if ".rodata" in l][0]
parts = sec.replace("[", " ").replace("]", " ").split()
ro_addr, ro_off = int(parts[3], 16), int(parts[4], 16)
blob = open("out/funcs_o1", "rb").read()


def cstr(addr):
    o = addr - ro_addr + ro_off
    return blob[o:blob.index(b"\0", o)].decode()


dis = run("./show.sh", "out/funcs_o1", "day_name")
table_addr = int(re.search(r"jmp\s+QWORD PTR \[rdi\*8\+(0x[0-9a-f]+)\]", dis).group(1), 16)
days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
got = []
for line in run(sys.executable, "-I", "jumptable.py", "out/funcs_o1", hex(table_addr), "7").splitlines():
    target = int(line.split("jumps to ")[1], 16)
    m = re.search(rf"\s{target:x}:\s+mov\s+eax,(0x[0-9a-f]+)", dis)
    got.append(cstr(int(m.group(1), 16)))
check(got == days, f"the jump table at {table_addr:#x} sends case 0..6 to Mon..Sun")

# 5. the PLT and GOT story, read from a running process
out = subprocess.run(["gdb", "-batch", "-ex", "break main", "-ex", "run", "-ex", "x/gx 0x404000", "out/funcs_o0"], capture_output=True, text=True)
plt = int(re.search(r"^([0-9a-f]+) <printf@plt>:", run("./show.sh", "out/funcs_o0", "printf@plt"), re.M).group(1), 16)
m = re.search(r"0x404000 <printf@got.plt>:\s+(0x[0-9a-f]+)", out.stdout + out.stderr)
check(m is not None and int(m.group(1), 16) == plt + 6, f"before the first call the GOT slot holds printf@plt+6 ({plt + 6:#x}): the push 0 of the stub")
out = subprocess.run(["gdb", "-batch", "-ex", "break *0x40132d", "-ex", "run", "-ex", "info symbol *(long*)0x404000", "out/funcs_o0"], capture_output=True, text=True)
check("printf in section .text of" in out.stdout and "libc.so.6" in out.stdout, "after the first call the slot holds printf's address in libc.so.6")

# 6. the challenge binary against models of the four functions
rng = random.Random(4)


def model_a(n):
    return bin(n).count("1")


def model_b(a, b):
    while b:
        a, b = b, a % b
    return a


def model_c(s):
    h = 7
    for ch in s.encode():
        h = (h * 31 + ch) & 0xFFFFFFFF
    return h


def model_d(n):
    return min(abs(n), 100)


ok = True
for _ in range(40):
    n = rng.randrange(0, 2**32)
    ok &= run("./out/mystery", "a", str(n)).strip() == str(model_a(n))
    x, y = rng.randrange(1, 10000), rng.randrange(1, 10000)
    ok &= run("./out/mystery", "b", str(x), str(y)).strip() == str(model_b(x, y))
    s = "".join(rng.choice("abcdefXYZ019 ") for _ in range(rng.randrange(1, 12)))
    ok &= run("./out/mystery", "c", s).strip() == str(model_c(s))
    v = rng.randrange(-300, 300)
    ok &= run("./out/mystery", "d", str(v)).strip() == str(model_d(v))
check(ok, "the stripped mystery program equals the four models on 40 random inputs each")
check(run("./out/mystery", "a", "255").strip() == "8" and run("./out/mystery", "b", "48", "18").strip() == "6"
      and run("./out/mystery", "c", "abc").strip() == "304891" and run("./out/mystery", "d", "-250").strip() == "100", "the four example outputs of the challenge text (8, 6, 304891, 100)")
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
