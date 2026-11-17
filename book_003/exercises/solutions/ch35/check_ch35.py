#!/usr/bin/env python3
"""check_ch35.py - re-derives every answer of Chapter 35 (Project 5, a bootable bare-metal program) from the reference kernel.

Run from anywhere:  python3 -I book_003/exercises/solutions/ch35/check_ch35.py   (the chapter must be built: `make -C book_003/chapters/35-*`)
Every ```values block of an answer file is compared with what this script measures.  The patches are applied to a copy of the
chapter's sources in a temporary directory and built there."""
import concurrent.futures, glob, os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = glob.glob(os.path.join(HERE, "..", "..", "..", "chapters", "35-*"))[0]
BIN = os.path.join(CH, "zig-out", "bin")
QEMU = ["-accel", "tcg", "-machine", "pc", "-cpu", "qemu64", "-m", "64", "-nodefaults", "-display", "none", "-no-reboot",
        "-device", "isa-debug-exit,iobase=0xf4,iosize=0x04"]
bad = 0


def ok(cond, what):
    global bad
    print(("pass  " if cond else "FAIL  ") + what)
    if not cond:
        bad += 1


def values(name):
    t = open(os.path.join(HERE, name), encoding="utf-8").read()
    m = re.search(r"```values\n(.*?)```", t, re.S)
    return dict(l.split(" = ", 1) for l in m.group(1).strip().split("\n"))


def run_kernel(elf, extra=()):
    p = subprocess.run(["qemu-system-x86_64"] + QEMU + ["-kernel", elf, "-serial", "stdio"] + list(extra), capture_output=True, timeout=60)
    return p.stdout.decode(errors="replace").replace("\r\n", "\n"), p.returncode


def accept(elf, *flags):
    p = subprocess.run([sys.executable, "-I", os.path.join(CH, "accept.py"), elf, "--fast", *flags], capture_output=True, text=True, timeout=300)
    return p.returncode == 0, p.stdout


def build_patched(patch):
    d = tempfile.mkdtemp(prefix="ch35_")
    shutil.copytree(os.path.join(CH, "src"), os.path.join(d, "src"))
    for f in ("build.zig", "link.ld"):
        shutil.copy(os.path.join(CH, f), d)
    p = subprocess.run(["patch", "-p0", "-s", "-i", os.path.join(HERE, patch)], cwd=d, capture_output=True, text=True)
    if p.returncode != 0:
        sys.exit("patch failed: " + p.stdout + p.stderr)
    p = subprocess.run(["zig", "build"], cwd=d, capture_output=True, text=True, timeout=900)
    if p.returncode != 0:
        sys.exit("zig build failed in " + d + ":\n" + p.stderr[-2000:])
    return d


# the four patched kernels are built at the same time
with concurrent.futures.ThreadPoolExecutor(4) as ex:
    futures = {n: ex.submit(build_patched, n + ".patch") for n in ("ex3", "ex4", "challenge", "doc")}
    dirs = {n: f.result() for n, f in futures.items()}
ref = os.path.join(BIN, "bm.elf")

# --- the reference kernel and the three control kernels
good, out = accept(ref)
ok(good, "the reference kernel is accepted by accept.py")
for fault, needle in (("no_idt", "divide error"), ("count_reserved", "not plausible"), ("no_pf_map", "no exit within")):
    good, out = accept(os.path.join(BIN, f"bm-{fault}.elf"))
    ok(not good and needle in out, f"control kernel {fault}: rejected ({needle!r} in the verdict)")

# --- exercise 1: QEMU's exception log
with tempfile.TemporaryDirectory() as d:
    log = os.path.join(d, "int.log")
    subprocess.run(["qemu-system-x86_64"] + QEMU + ["-kernel", ref, "-serial", "null", "-d", "int", "-D", log], capture_output=True, timeout=60)
    ev = [l for l in open(log).read().split("\n") if re.match(r" *\d+: v=", l)]
v = values("ex1-answer.md")
m1 = re.match(r" *\d+: v=(\w+) e=(\w+) .* IP=(\w+:)0*(\w{8}) ", ev[0])
m2 = re.match(r" *\d+: v=(\w+) e=(\w+) .*CR2=(\w+)", ev[1])
ok(len(ev) == 2, "ex1: QEMU logs exactly two exceptions")
ok((m1.group(1), m1.group(2), m1.group(3) + m1.group(4)) == (v["vector_1"], v["error_1"], v["ip_1"]), "ex1: the divide error: vector 00, no error code, IP 0008:00100804")
ok((m2.group(1), m2.group(2), m2.group(3)) == (v["vector_2"], v["error_2"], v["cr2_2"]), "ex1: the page fault: vector 0e, error code 0002, CR2 0000000000800000")
text, status = run_kernel(ref)
ok("eip=0x00100804" in text, "ex1: the kernel printed the same eip as QEMU's IP")

# --- exercise 2: the first instruction under gdb (qemu-system-i386: the 32-bit register layout)
port = 18651
q = subprocess.Popen(["qemu-system-i386", "-accel", "tcg", "-machine", "pc", "-cpu", "qemu32", "-m", "64", "-nodefaults", "-display", "none",
                      "-no-reboot", "-kernel", ref, "-serial", "null", "-gdb", f"tcp:127.0.0.1:{port}", "-S"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    g = subprocess.run(["gdb", "-batch", "-nx", "-ex", f"file {ref}", "-ex", f"target remote 127.0.0.1:{port}", "-ex", "hbreak _start", "-ex", "continue",
                        "-ex", "info registers eax ebx eip", "-ex", "x/wx $ebx", "-ex", "kill"], capture_output=True, text=True, timeout=60)
finally:
    q.kill(); q.wait()
v = values("ex2-answer.md")
eax = re.search(r"^eax\s+(0x[0-9a-f]+)", g.stdout, re.M)
ebx = re.search(r"^ebx\s+(0x[0-9a-f]+)", g.stdout, re.M)
flags = re.search(r"^0x[0-9a-f]+:\s+(0x[0-9a-f]+)", g.stdout, re.M)
nm = subprocess.run(["nm", ref], capture_output=True, text=True).stdout
start = int(re.search(r"^([0-9a-f]+) T _start$", nm, re.M).group(1), 16)
eip = re.search(r"^eip\s+(0x[0-9a-f]+)", g.stdout, re.M)
ok(eax and eax.group(1) == v["magic"], "ex2: eax holds the Multiboot magic at the first instruction")
ok(ebx and 0 < int(ebx.group(1), 16) < 0x100000, "ex2: ebx points below 1 MiB")
ok(flags and int(flags.group(1), 16) & 0x40, "ex2: bit 6 of the boot-information flags (memory map valid) is set")
ok(eip and int(eip.group(1), 16) == start, "ex2: eip is the address of _start")

# --- exercise 3: a memory test in the legacy hole
text, status = run_kernel(os.path.join(dirs["ex3"], "zig-out", "bin", "bm.elf"))
v = values("ex3-answer.md")
ok(text.strip().split("\n")[-1] == v["last_line"] and str(status) == v["qemu_status"], "ex3: the kernel refuses the range and exits with code 6 (QEMU status 13)")
good, _ = accept(os.path.join(dirs["ex3"], "zig-out", "bin", "bm.elf"))
ok(not good, "ex3: accept.py rejects the kernel")

# --- exercise 4: ud2
text, status = run_kernel(os.path.join(dirs["ex4"], "zig-out", "bin", "bm.elf"))
v = values("ex4-answer.md")
ok(v["exception_line"] in text and v["survived_line"] in text, "ex4: the invalid-opcode exception is handled and the kernel carries on")
good, _ = accept(os.path.join(dirs["ex4"], "zig-out", "bin", "bm.elf"))
ok(good, "ex4: accept.py still accepts the kernel")

# --- exercise 5: the arithmetic
v = values("ex5-answer.md")
for tag, a in (("a", 0x00800000), ("b", 0x00BFF123), ("c", 0x00401000)):
    ok((a >> 22, (a >> 12) & 0x3FF, f"0x{a & 0xFFF:03x}") == (int(v[tag + "_dir"]), int(v[tag + "_table"]), v[tag + "_offset"]), f"ex5: address {a:#010x}")

# --- challenge: a timer
text, status = run_kernel(os.path.join(dirs["challenge"], "zig-out", "bin", "bm.elf"))
v = values("challenge-answer.md")
ok(v["timer_line"] in text, "challenge: five timer interrupts are counted")
good, _ = accept(os.path.join(dirs["challenge"], "zig-out", "bin", "bm.elf"))
ok(good, "challenge: accept.py accepts the kernel with the timer")

# --- documentation exercise: the page-fault error code
v = values("doc-answer.md")
text, status = run_kernel(os.path.join(dirs["doc"], "zig-out", "bin", "bm.elf"))
ok(f"err={v['read_err']} mapped" in text, "doc: a read of the unmapped page gives error code 0")
text, status = run_kernel(ref)
ok(f"err={v['write_err']} mapped" in text, "doc: a write gives error code 2")
sdm = os.path.join(CH, "..", "..", "..", "reference", "manuals", "vendor", "intel-sdm.pdf")
t = subprocess.run(["pdftotext", "-layout", "-f", "3297", "-l", "3298", sdm, "-"], capture_output=True, text=True).stdout
ok("Figure 5-12. Page-Fault Error Code" in t and "The access causing the fault was a write" in t and "W/R" in t, "doc: the cached SDM, page 3297, has Figure 5-12 with the W/R bit")

for d in dirs.values():
    shutil.rmtree(d, ignore_errors=True)
print("FAILED" if bad else "pass")
sys.exit(1 if bad else 0)
