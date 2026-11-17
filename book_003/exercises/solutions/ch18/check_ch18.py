#!/usr/bin/env python3
"""check_ch18.py - re-derive the answers of Chapter 18's exercises (run `make` in the chapter first).
Builds two extra kernels (exercises 2+3, the keyboard challenge) with `zig build -Dkernel=... --prefix`: a few minutes."""
import os, re, struct, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "18-interrupts-and-exceptions"))
CH17 = os.path.join(os.path.dirname(CH), "17-building-a-bootloader")
sys.path.insert(0, CH17)
sys.path.insert(0, CH)
sys.path.insert(0, HERE)
import qemu_boot, gdb_session, keys

fails = 0


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else f"  ({detail})"))
    fails += 0 if ok else 1


def sh(cmd, cwd=CH, timeout=1200):
    p = subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    return p.returncode, p.stdout + p.stderr


def disk_for(kernel_disk, out):
    rc, txt = sh(f"python3 {CH17}/mkdisk.py {out} {CH17}/out/stage1.bin {CH17}/out/entry.bin {CH17}/zig-out/bin/loader.bin {kernel_disk} x")
    assert rc == 0, txt
    return out


def boot(img, cmdline):
    st, text = qemu_boot.boot(img, cmdline)
    return qemu_boot.exit_code(st), text


disk = os.path.join(CH, "out/disk.img")
elf = os.path.join(CH, "zig-out/bin/kernel")

# ex1: the gate of vector 14, read from the debugger
nm = subprocess.run(["nm", elf], capture_output=True, text=True).stdout
table = int(re.search(r"^([0-9a-f]+) b idt\.table$", nm, re.M).group(1), 16)
with tempfile.TemporaryDirectory() as tmp:
    gdbf = os.path.join(tmp, "idt.gdb")
    open(gdbf, "w").write(f"""set pagination off
set confirm off
file {elf}
target remote 127.0.0.1:19632
hbreak isr.dispatch
continue
x/2gx {table + 14 * 16:#x}
x/2gx {table:#x}
""")
    out = gdb_session.session(disk, "scenario=div0", gdbf, 19632)
    words = re.findall(r"0x[0-9a-f]+(?: <[^>]*>)?:\t(0x[0-9a-f]{16})\t(0x[0-9a-f]{16})", out)
    check("ex1 gdb printed the gates of vectors 14 and 0", len(words) == 2, out)
    if len(words) == 2:
        def decode(lo, hi):
            lo, hi = int(lo, 16), int(hi, 16)
            return dict(offset=(lo & 0xFFFF) | ((lo >> 48) << 16) | (hi << 32), selector=(lo >> 16) & 0xFFFF, ist=(lo >> 32) & 7, kind=(lo >> 40) & 0xF, dpl=(lo >> 45) & 3, present=(lo >> 47) & 1)
        g14, g0 = decode(*words[0]), decode(*words[1])
        check("ex1 gate 14: selector 8, interrupt gate (0xE), present, DPL 0, IST 0", (g14["selector"], g14["kind"], g14["present"], g14["dpl"], g14["ist"]) == (8, 0xE, 1, 0, 0), g14)
        dis = subprocess.run(["objdump", "-d", "-M", "intel", f"--start-address={g14['offset']:#x}", f"--stop-address={g14['offset'] + 8:#x}", elf], capture_output=True, text=True).stdout
        dis0 = subprocess.run(["objdump", "-d", "-M", "intel", f"--start-address={g0['offset']:#x}", f"--stop-address={g0['offset'] + 8:#x}", elf], capture_output=True, text=True).stdout
        check("ex1 the stub of vector 14 starts with `push 0xe` (no placeholder: the processor pushed the error code)", re.search(r"push\s+0xe\n.*jmp", dis, re.S) is not None and "push   0x0" not in dis.split("push   0xe")[0], dis)
        check("ex1 the stub of vector 0 pushes a 0 placeholder first, then 0x0 (the vector)", dis0.count("push   0x0") == 2, dis0)

# ex2 + ex3: one extra kernel
with tempfile.TemporaryDirectory() as tmp:
    rc, txt = sh(f"zig build -Dkernel=../../exercises/solutions/ch18/ex23_kernel.zig --prefix {tmp}/ex23")
    check("ex2/ex3 the kernel builds", rc == 0, txt[-300:])
    img = disk_for(f"{tmp}/ex23/bin/kernel.disk", f"{tmp}/ex23.img")
    c, t = boot(img, "scenario=pfw")
    check("ex2 a write to the unmapped page: error code 2 (bit 1 = write), cr2=40000000", c == 0x10 and "page fault error=2 cr2=40000000: page not present, write, supervisor mode" in t, t)
    c, t = boot(img, "scenario=div0skip")
    check("ex3 stepping over `divl %ecx`: the program survives with eax=1", c == 0x10 and "survived the divide error: eax=1" in t, t)

    # challenge: the keyboard
    rc, txt = sh(f"zig build -Dkernel=../../exercises/solutions/ch18/challenge_keys.zig --prefix {tmp}/keys")
    check("challenge: the keyboard kernel builds", rc == 0, txt[-300:])
    img = disk_for(f"{tmp}/keys/bin/kernel.disk", f"{tmp}/keys.img")
    c, t = keys.run(img)
    check("challenge: `sendkey a` gives the scancodes 0x1e (press) and 0x9e (release)", c == 0x10 and "keys: scancode 0x1e" in t and "keys: scancode 0x9e" in t, t)

# ex4: tick rates
for hz, div in ((100, 11931), (1000, 1193), (18, 66287)):
    pass
rates = {hz: 1193182 // hz for hz in (100, 1000, 18)}
check("ex4 divisors: 100 Hz -> 11931, 1000 Hz -> 1193, 18 Hz -> 66287 (which does NOT fit in 16 bits: > 65535)", rates == {100: 11931, 1000: 1193, 18: 66287} and rates[18] > 65535, rates)
check("ex4 actual rates 100.0069 Hz and 1000.1526 Hz (the divisor is an integer)", round(1193182 / 11931, 4) == 100.0069 and round(1193182 / 1193, 4) == 1000.1526, (1193182 / 11931, 1193182 / 1193))

# ex5: sti is followed by hlt
dis = subprocess.run(["objdump", "-d", "-M", "intel", elf], capture_output=True, text=True).stdout
lines = [l.split("\t")[-1].strip() for l in dis.splitlines() if "\t" in l]
idx = [i for i, l in enumerate(lines) if l == "sti"]
check("ex5 every `sti` in the kernel is immediately followed by `hlt`", bool(idx) and all(lines[i + 1] == "hlt" for i in idx), lines[idx[0]:idx[0] + 2] if idx else "no sti")

# doc: Table 7-1 error-code column
def page(n):
    rc, t = sh(f"pdftotext -f {n} -l {n} -layout ../../../reference/manuals/vendor/intel-sdm.pdf -", timeout=300)
    return t


text = page(3352) + page(3353)
yes = set()
for l in text.splitlines():
    m = re.match(r"^\s*(\d+)\s+(#\w+)\s+.*?\b(Yes|No)\b", l)
    if m and m.group(3) == "Yes":
        yes.add(int(m.group(1)))
check("doc: Table 7-1 (pages 3352-3353) marks vectors 8, 10, 11, 12, 13, 14, 17, 21 as pushing an error code", yes == {8, 10, 11, 12, 13, 14, 17, 21}, sorted(yes))
src = open(os.path.join(CH, "kernel/isr.zig")).read()
ours = set(int(x) for x in re.search(r"(\d+(?:, \d+)+) => true", src).group(1).split(", "))
check("doc: the kernel's list is the manual's plus 29 and 30 (AMD's #VC and #SX)", ours - yes == {29, 30} and yes <= ours, sorted(ours))

# broken program
broken = os.path.join(CH, "out/broken.img")
brk_elf = os.path.join(CH, "out/broken/bin/kernel")
c, t = boot(broken, "scenario=int3")
check("broken: the breakpoint handler ran, then a general protection fault (vector 13) inside the exit stub", c == 0x7C and "exception 3 (breakpoint)" in t and "exception 13 (general protection fault) error=0" in t, t)
rc, log = sh(f"python3 -I scenario.py --disk out/broken.img --elf out/broken/bin/kernel --int-log int3")
check("broken: QEMU's log shows the vector-13 fault at isr_common (the iretq)", "v=0d e=0000 fault at isr.isr_common+" in log, log)
d_ok = subprocess.run(["objdump", "-d", "-M", "intel", "--disassemble=isr_common", elf], capture_output=True, text=True).stdout
d_bad = subprocess.run(["objdump", "-d", "-M", "intel", "--disassemble=isr_common", brk_elf], capture_output=True, text=True).stdout
check("broken: the good stub has `add rsp,0x10` before iretq; the broken one does not", "add    rsp,0x10" in d_ok and "add    rsp,0x10" not in d_bad and "iretq" in d_bad, d_bad[-300:])

print("pass" if fails == 0 else f"{fails} FAILED")
sys.exit(1 if fails else 0)
