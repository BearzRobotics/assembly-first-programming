#!/usr/bin/env python3
"""check_riscv.py - tests for Chapter 30: every program runs on QEMU's RISC-V "virt" machine, and does what the chapter says."""
import os, re, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
fails = 0
def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + extra)); fails += not ok
def qemu(elf, text="", bios="none", timeout=30):
    p = subprocess.run(["qemu-system-riscv64", "-machine", "virt", "-bios", bios, "-kernel", elf, "-nographic", "-serial", "stdio",
                        "-monitor", "none", "-display", "none"], input=text.encode(), capture_output=True, timeout=timeout)
    return p.returncode, p.stdout.decode(errors="replace")
subprocess.run(["make", "-s", "all"], check=True)

rc, out = qemu("hello.elf")
check(rc == 0 and out == "Hello from RISC-V!\n", "hello: prints its greeting and powers the machine off (exit status 0)", repr(out))
rc, out = qemu("hello_sbi.elf", bios="default"); out = out.replace("\r\n", "\n")   # the firmware's console adds a carriage return
check(rc == 0 and out.endswith("Hello from supervisor mode, by SBI!\n") and "OpenSBI" in out, "hello_sbi: OpenSBI starts it in supervisor mode and its greeting follows the firmware's banner", out[-200:])
rc, out = qemu("frames.elf")
check(out == "square(12) = 144\nfact(10) = 3628800\n", "frames: square(12) = 144 and fact(10) = 3628800", repr(out))
rc, out = qemu("div0.elf")
check(out == "7 / 0 = -1, 7 % 0 = 7, top bit of (-2^63) / -1 = 1\n", "div0: dividing by zero gives -1 and the dividend, and does not trap", repr(out))
t0 = time.time(); rc, out = qemu("tick.elf"); dt = time.time() - t0
check(rc == 0 and out == "tick 1\ntick 2\ntick 3\n", "tick: three timer interrupts, 0.1 s apart, reach the handler and the main loop", repr(out))
check(dt > 0.3, f"tick: it really waited (the run took {dt:.2f} s, at least 0.3)")

# the command interface
rc, out = qemu("cmd.elf", open("cmd.in").read())
check(rc == 0 and out == open("cmd.expected").read(), "cmd: the scripted session gives the recorded transcript", out)
f = re.search(r"Fault: mcause=5 at 0x([0-9a-f]{8}), address 0x0000099999999999\n", out)
check(f is not None, "cmd: peek at an unmapped address ends in the trap handler: mcause 5 (load access fault) and the bad address", out)
if f:
    sym = subprocess.run(["llvm-objdump", "-d", "cmd.elf"], capture_output=True, text=True).stdout
    line = [l for l in sym.splitlines() if l.strip().startswith(f.group(1).lstrip("0") + ":")]
    check(line and "lbu" in line[0], f"cmd: the address in the message, 0x{f.group(1)}, is an lbu instruction in cmd.elf", str(line))
rc, out = qemu("cmd.elf", "time\ntime\nquit\n")
n = [int(x) for x in re.findall(r"> time\n(\d+)\n", out)]
check(len(n) == 2 and n[1] > n[0], "cmd: time reads a clock that moves forward", str(n))
rc, out = qemu("cmd.elf", "mod 3\nmod 8\nmod 9\nmod 12\nmod 13\nmod 18\nmod 19\nmod 0\nmod -1\nmod 99999999999999999999\nmod 007\nquit\n")
got = re.findall(r"> mod (\S+)\n(.*)\n", out)
want = [("3", "Modifier: -1"), ("8", "Modifier: -1"), ("9", "Modifier: 0"), ("12", "Modifier: 0"), ("13", "Modifier: +1"), ("18", "Modifier: +1"),
        ("19", "Score must be 3 to 18."), ("0", "Score must be 3 to 18."), ("-1", "Score must be 3 to 18."),
        ("99999999999999999999", "Score must be 3 to 18."), ("007", "Modifier: -1")]
check(got == want, "cmd: the modifier rule at every edge, including too many digits and leading zeros", str(got))
rc, out = qemu("cmd.elf", "peek zz\npeek\nhelpx\nHELP\n  help\nquit\n")
check(out.count("Address must be hexadecimal.") == 2 and out.count("Unknown command") == 3 and "Commands: help" not in out, "cmd: bad addresses, near-miss and wrong-case commands are refused; leading spaces are not skipped", out)
# reading a device register is not always harmless: reading the UART's data register takes the next typed byte
rc, out = qemu("cmd.elf", "peek 10000000\nhelp\nquit\n")
check("> peek 10000000\n0x68\n> elp\nUnknown command. Type help.\n" in out, "cmd: peek 10000000 reads (and removes) the next typed byte: the h of help (0x68) is gone", out)

# the line editor: backspace
rc, out = qemu("cmd.elf", "mod 1\x082\x083\nquit\n")
check("> mod 1\x08 \x082\x08 \x083\nModifier: -1\n" in out, "cmd: backspace erases (the echo sends backspace, space, backspace)", repr(out))

# the debugger
dbg = subprocess.run(["./debug.sh"], capture_output=True, text=True, timeout=120).stdout
check("pc = 0x0000000000001000" in dbg and "0x1000: auipc  t0, 0x0" in dbg, "debug: QEMU starts at 0x1000, in its boot ROM, before our code", dbg[:400])
check('0x80000054: "Hello from RISC-V!\\n"' in dbg and re.search(r"t1 = 0x0+48", dbg), "debug: at puts, a0 points at the message; after three steps t1 is 0x48, the letter H", dbg[-600:])

# code size
sizes = subprocess.run(["make", "-s", "size"], capture_output=True, text=True).stdout
m = re.findall(r"(\d+) bytes of code and constants in (\S+)", sizes)
check(len(m) == 2 and int(m[1][0]) < int(m[0][0]), f"size: the compressed-instruction build is smaller ({m})", sizes)
text = subprocess.run(["llvm-size", "hello.elf"], capture_output=True, text=True).stdout.split("\n")[1].split()[0]
check(int(text) == 104, f"size: hello.elf is 104 bytes of code and data (got {text})")

# the encodings
enc = subprocess.run(["make", "-s", "encodings"], capture_output=True, text=True).stdout
words = dict(re.findall(r"<(\w+)>:\n\s+[0-9a-f]+: ([0-9a-f]{8})", enc))
check(words == {"r_type": "00c58533", "i_type": "ffb58513", "s_type": "00a13823", "b_type": "feb50ae3", "u_type": "12345537", "j_type": "fedff0ef"}, "encodings: the six words", str(words))
def fields(w, lo, hi): return (w >> lo) & ((1 << (hi - lo + 1)) - 1)
w = int("00c58533", 16)
check((fields(w, 0, 6), fields(w, 7, 11), fields(w, 12, 14), fields(w, 15, 19), fields(w, 20, 24), fields(w, 25, 31)) == (0x33, 10, 0, 11, 12, 0), "encodings: add a0, a1, a2 = opcode 0x33, rd 10, funct3 0, rs1 11, rs2 12, funct7 0")
w = int("ffb58513", 16)
check((fields(w, 0, 6), fields(w, 7, 11), fields(w, 15, 19), fields(w, 20, 31)) == (0x13, 10, 11, 0xFFB), "encodings: addi a0, a1, -5 = opcode 0x13, rd 10, rs1 11, imm 0xFFB (-5 in 12 bits)")
w = int("00a13823", 16)
imm = (fields(w, 25, 31) << 5) | fields(w, 7, 11)
check((fields(w, 0, 6), fields(w, 12, 14), fields(w, 15, 19), fields(w, 20, 24), imm) == (0x23, 3, 2, 10, 16), "encodings: sd a0, 16(sp): the offset 16 is split between bits 7-11 and 25-31")
w = int("feb50ae3", 16)
imm = (fields(w, 31, 31) << 12) | (fields(w, 7, 7) << 11) | (fields(w, 25, 30) << 5) | (fields(w, 8, 11) << 1)
imm = imm - (1 << 13) if imm & (1 << 12) else imm
check(imm == -12, "encodings: beq a0, a1, r_type at address 12 jumps back 12 bytes (offset -12, spread over four fields)")

# the memory map
mp = subprocess.run(["make", "-s", "map"], capture_output=True, text=True).stdout
check("serial@10000000" in mp and "test@100000" in mp and "memory@80000000" in mp, "map: QEMU's own device list has the UART, the test finisher and RAM", mp)

# the broken program and its fix
for d, expect_rc, expect_out in (("broken", 124, "Hello\nWorld\n"), ("solutions", 0, "Hello\nWorld\nDone.\n")):
    path = os.path.join("..", "..", "debugging", d, "30-forgot-ra")
    subprocess.run(["make", "-s", "-C", path], check=True)
    elf = os.path.join(path, "broken.elf" if d == "broken" else "fixed.elf")
    try:
        rc, out = qemu(elf, timeout=4)
    except subprocess.TimeoutExpired:
        rc, out = 124, ""
    if rc == 124 and not out:
        p = subprocess.Popen(["qemu-system-riscv64", "-machine", "virt", "-bios", "none", "-kernel", elf, "-nographic", "-serial", "stdio", "-monitor", "none", "-display", "none"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
        time.sleep(2); p.kill(); out = p.communicate()[0].decode()
    check(out == expect_out and (rc == expect_rc or d == "broken"), f"30-forgot-ra ({d}): " + ("prints two lines and hangs" if d == "broken" else "prints three lines and powers off"), repr(out))
    subprocess.run(["make", "-s", "-C", path, "clean"])

# other languages
if subprocess.run(["which", "clang"], capture_output=True).returncode == 0:
    r = subprocess.run("clang --target=riscv64 -march=rv64im -mabi=lp64 -O1 -ffreestanding -nostdlib -fuse-ld=lld -Wl,-T,virt.ld -o languages/hello_c.elf languages/hello.c", shell=True, capture_output=True, text=True)
    check("relocation R_RISCV_HI20 out of range" in r.stderr, "C without -mcmodel=medany: the linker says the address does not fit (RAM is at 0x80000000, beyond the default code model)", r.stderr[-300:])
    r = subprocess.run("clang --target=riscv64 -march=rv64im -mabi=lp64 -mcmodel=medany -O1 -ffreestanding -nostdlib -fuse-ld=lld -Wl,-T,virt.ld -o languages/hello_c.elf languages/hello.c", shell=True, capture_output=True, text=True)
    rc, out = qemu("languages/hello_c.elf") if r.returncode == 0 else (1, r.stderr)
    check(out == "Hello from C on RISC-V!\n", "C: with -mcmodel=medany the same greeting runs", out)
    cs = subprocess.run(["llvm-size", "languages/hello_c.elf"], capture_output=True, text=True).stdout.split("\n")[1].split()[0]
    check(cs == "113", f"C: hello_c.elf is 113 bytes of code and data (clang 21.1.8, -O1): got {cs}")
else:
    print("skip  clang is not installed: the C checks were not run")
if subprocess.run(["which", "zig"], capture_output=True).returncode == 0:
    r = subprocess.run("zig build-exe -target riscv64-freestanding -mcpu generic_rv64+m -mcmodel medany -O ReleaseSmall -T virt.ld -femit-bin=languages/hello_zig.elf languages/hello.zig", shell=True, capture_output=True, text=True)
    rc, out = qemu("languages/hello_zig.elf") if r.returncode == 0 else (1, r.stderr)
    check(out == "Hello from Zig on RISC-V!\n", "Zig: the same greeting runs", out)
    zs = subprocess.run(["llvm-size", "languages/hello_zig.elf"], capture_output=True, text=True).stdout.split("\n")[1].split()[0]
    check(zs == "215", f"Zig: hello_zig.elf is 215 bytes of code and data (Zig 0.17.1, ReleaseSmall): got {zs}")
else:
    print("skip  zig is not installed: the Zig check was not run")
# the checked-in compiler output is current (only for the clang version it was made with)
ver = subprocess.run(["clang", "--version"], capture_output=True, text=True).stdout
if "21.1.8" in ver:
    for tgt, fn in (("--target=riscv64 -march=rv64im", "languages/mod.rv64.s"), ("--target=x86_64 -masm=intel -fno-asynchronous-unwind-tables", "languages/mod.x86_64.s")):
        new = subprocess.run(f"clang {tgt} -O1 -S -o - languages/mod.c", shell=True, capture_output=True, text=True).stdout
        check(new == open(fn).read(), f"{fn} is what clang 21.1.8 produces now")
else:
    print("skip  clang is not version 21.1.8: the checked-in compiler output was not compared")
subprocess.run(["make", "-s", "clean"])
print("pass" if not fails else f"{fails} FAILED")
sys.exit(1 if fails else 0)
