#!/usr/bin/env python3
"""test_fw.py - the chapter's tests: every firmware is run (RISC-V under QEMU, AVR under simavr) and its output compared with expected/;
the two targets that cannot run here (RISC-V 32-bit, Cortex-M3) are checked for what the file says about itself; then the controls.
`python3 test_fw.py --update` rewrites expected/ (read the diff before committing)."""
import os, re, shutil, struct, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rvrun

HERE = rvrun.HERE
BIN = os.path.join(HERE, "zig-out", "bin")
fails = 0
update = "--update" in sys.argv


def check(ok, what):
    global fails
    print(("pass  " if ok else "FAIL  ") + what)
    fails += not ok


def sh(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True, cwd=HERE, timeout=120).stdout


def expected(name, got):
    path = os.path.join(HERE, "expected", name + ".expected")
    if update:
        open(path, "w").write(got)
    return open(path).read()


def simavr(name):
    return subprocess.run([os.path.join(HERE, "out", "simrun"), os.path.join(BIN, name + ".elf")], capture_output=True, text=True, timeout=120).stdout


# ---- RISC-V under QEMU
out, rc = rvrun.run("fw-rv64")
check(rc == 0 and out == expected("fw-rv64", out), "fw-rv64: output equals expected/fw-rv64.expected and the exit status is 0 (pass)")
check("bss: 16 of 16 words are zero" in out and "counter is 42" in out, "fw-rv64: .data starts at 41 (becomes 42) and .bss is all zero after startup, although the RAM was filled with 0xA5 first")
bad, rc = rvrun.run("fw-rv64-nobss")
check("bss: 0 of 16 words are zero" in bad, "control: without the .bss clearing loop no word of .bss is zero (RAM was dirty)")
out, rc = rvrun.run("hello-riscv64")
check(out == expected("hello-riscv64", out), "hello-riscv64: runs on the virt machine")

# ---- AVR under simavr (simulated time: the output never depends on how fast this machine is)
out = simavr("fw-avr")
check(out == expected("fw-avr", out), "fw-avr: serial text, LED edges and their times equal expected/fw-avr.expected")
leds = re.findall(r"\[\s*([0-9.]+) ms\] LED B5 (on|off)", out)
on = [float(t) for t, s in leds if s == "on"]
check(len(on) == 3 and all(abs((b - a) - 200.0) < 0.01 for a, b in zip(on, on[1:])), "fw-avr: the LED goes high every 200 ms (100 ms on, 100 ms off), timed by Timer 1")
out = simavr("hello-avr")
check(out == expected("hello-avr", out), "hello-avr: runs in simavr")

# ---- built, not run
h = sh("llvm-readelf", "-h", os.path.join(BIN, "hello-riscv32.elf"))
check("ELF32" in h and "RISC-V" in h, "hello-riscv32: a 32-bit RISC-V ELF file (built, not run: there is no qemu-system-riscv32 here)")
h = sh("llvm-readelf", "-h", os.path.join(BIN, "hello-thumb.elf"))
check("ELF32" in h and "ARM" in h, "hello-thumb: a 32-bit ARM ELF file (built, not run: there is no qemu-system-arm here)")
subprocess.run(["llvm-objcopy", "-O", "binary", "-j", ".vectors", os.path.join(BIN, "hello-thumb.elf"), "/tmp/ch20_vectors.bin"], check=True)
words = struct.unpack("<II", open("/tmp/ch20_vectors.bin", "rb").read()[:8])
os.unlink("/tmp/ch20_vectors.bin")
sp, reset = words
entry = int(re.search(r"Entry point address:\s+(0x[0-9a-f]+)", h).group(1), 16)
check(sp == 0x20010000 and reset & 1 == 1 and reset == entry, "hello-thumb: vector table word 0 is the top of RAM (0x20010000), word 1 is the reset handler with the Thumb bit set")

# ---- the size table
t = sh("python3", "sizes.py")
check(t == expected("sizes", t), "sizes.py: the table equals expected/sizes.expected")

# ---- the debugger session
if shutil.which("lldb"):
    d = subprocess.run(["./debug.sh"], capture_output=True, text=True, cwd=HERE, timeout=120).stdout
    check(d == expected("debug", d), "debug.sh: the LLDB session against QEMU's gdb stub equals expected/debug.expected")
else:
    print("skip  debug.sh: lldb is not installed")

# ---- the comparison itself
good = open(os.path.join(HERE, "expected", "fw-rv64.expected")).read()
check(good.replace("counter is 42", "counter is 41") != good, "control: the comparison rejects a text that differs (the startup bug that leaves .data at 41)")
sys.exit(1 if fails else 0)
