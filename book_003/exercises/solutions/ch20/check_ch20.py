#!/usr/bin/env python3
"""check_ch20.py - runs every solution of chapter 20 and compares with what the answers say."""
import os, re, shutil, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "../../../chapters/20-embedded-systems"))
sys.path.insert(0, CH)
import rvrun

fails = 0
def check(ok, what):
    global fails
    print(("pass  " if ok else "FAIL  ") + what)
    fails += not ok

def sh(*a, cwd=HERE, timeout=1800):
    return subprocess.run(a, capture_output=True, text=True, timeout=timeout, cwd=cwd)

b = sh("zig", "build")
check(b.returncode == 0, "the solutions build (zig build)")
SIM = os.path.join(CH, "out", "simrun")

# ex1
size = sh("llvm-size", "-A", os.path.join(CH, "zig-out/bin/fw-rv64.elf")).stdout
nm = sh("llvm-nm", "-S", "-n", os.path.join(CH, "zig-out/bin/fw-rv64.elf")).stdout
sec = {m[0]: int(m[1]) for m in re.findall(r"^(\.\w+)\s+(\d+)\s+\d+$", size, re.M)}
sym = {m[2]: int(m[1], 16) for m in re.findall(r"^([0-9a-f]+) ([0-9a-f]+) [bBdD] (\S+)$", nm, re.M)}
check(sec[".data"] == 4 and sec[".bss"] == 320 and sym["fw_rv.counter"] == 4 and sym["fw_rv.table"] == 0x40 and sym["fw_rv.pool_memory"] == 0x100,
      "ex1: .data is 4 bytes (counter), .bss is 320 (table 64 + pool 256)")
asz = sh("llvm-size", "-A", os.path.join(CH, "zig-out/bin/fw-avr.elf")).stdout
asec = {m[0]: int(m[1]) for m in re.findall(r"^(\.\w+)\s+(\d+)\s+\d+$", asz, re.M)}
check(asec[".data"] == 23 and asec[".bss"] == 1, "ex1: on the AVR .data is 23 bytes (both string literals) and .bss is 1")

# ex2
a, _ = rvrun.run("fw-rv64")
c, _ = rvrun.run("fw-rv64-nobss")
check("bss: 16 of 16 words are zero" in a and "bss: 0 of 16 words are zero" in c, "ex2: with the clearing loop 16 of 16 words are zero, without it 0 of 16")

# ex3, ex5, challenge
t = sh("zig", "build", "test", "--summary", "all")
check(t.returncode == 0 and "test success" in t.stderr + t.stdout, "ex3, ex5 and the challenge: their host tests pass")

# ex4
out = sh(SIM, "zig-out/bin/ex4_blink.elf").stdout
on = [float(m) for m in re.findall(r"\[\s*([0-9.]+) ms\] LED B5 on", out)]
off = [float(m) for m in re.findall(r"\[\s*([0-9.]+) ms\] LED B5 off", out)]
check(len(on) == 2 and abs((on[1] - on[0]) - 1000.0) < 0.01 and abs((off[1] - on[0]) - 250.0) < 0.01,
      "ex4: the LED is on for 250 ms and the period is 1000 ms")

# ex6
if shutil.which("lldb"):
    d = sh("./ex6_debug.sh").stdout
    check(re.search(r"^0x[0-9a-f]+: 0xa5a5a5a5 0xa5a5a5a5$", d, re.M) is not None, "ex6: lldb reads 0xa5a5a5a5 in the first two words of fw_rv.table")
else:
    print("skip  ex6: lldb is not installed")

# documentation exercise
a = sh(SIM, "zig-out/bin/doc_baud_103.elf").stdout
b2 = sh(SIM, "zig-out/bin/doc_baud_51.elf").stdout
ta = float(re.search(r"\[\s*([0-9.]+) ms\]", a).group(1))
tb = float(re.search(r"\[\s*([0-9.]+) ms\]", b2).group(1))
check(abs(ta / tb - 2.0) < 0.05, f"doc: halving UBRR doubles the speed (ratio {ta / tb:.3f})")
ds = os.path.join(CH, "../../../reference/manuals/vendor/atmega328p-datasheet.pdf")
if shutil.which("pdftotext") and os.path.exists(ds):
    txt = sh("pdftotext", ds, "-").stdout
    check("#define MYUBRR FOSC/16/BAUD-1" in txt and "UBRRn + 1" in txt, "doc: the cached data sheet contains the formula and the example macro")
sys.exit(1 if fails else 0)
