#!/usr/bin/env python3
"""check_ch17.py - re-derive the answers of Chapter 17's exercises from the chapter's own build (run `make` there first).
Builds two extra kernels (exercise 3 and the challenge) with `zig build -Dkernel=... --prefix`, so it takes a few minutes."""
import os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "17-building-a-bootloader"))
sys.path.insert(0, CH)
import qemu_boot

fails = 0


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else f"  ({detail})"))
    fails += 0 if ok else 1


def sh(cmd, cwd=CH, timeout=900):
    p = subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    return p.returncode, p.stdout + p.stderr


def disk_with(kernel, cmdline, out):
    rc, txt = sh(f"python3 mkdisk.py {out} out/stage1.bin out/entry.bin zig-out/bin/loader.bin {kernel} '{cmdline}'")
    assert rc == 0, txt
    return out


def boot(img, cmdline=None):
    st, text = qemu_boot.boot(img, cmdline)
    return qemu_boot.exit_code(st), text


disk = os.path.join(CH, "out", "disk.img")
data = open(disk, "rb").read()

# ex1: the layout
check("ex1 stage 1 is one sector ending in 55 AA", os.path.getsize(os.path.join(CH, "out/stage1.bin")) == 512 and data[510:512] == b"\x55\xaa")
check("ex1 the kernel's ELF magic is at LBA 65 (byte 33280)", data[65 * 512:65 * 512 + 4] == b"\x7fELF")
check("ex1 the command line is in LBA 257", data[257 * 512:257 * 512 + 14] == b"scenario=hello" and len(data) == 258 * 512)
check("ex1 entry.bin (294 bytes) ends well before the loader at 0x1000", os.path.getsize(os.path.join(CH, "out/entry.bin")) == 294)
check("ex1 the loader starts at byte 0x1000 of its area: LBA 9", data[512 + 0x1000:512 + 0x1000 + 4] == open(os.path.join(CH, "zig-out/bin/loader.bin"), "rb").read()[:4])

# ex2: corrupt the ELF magic
with tempfile.TemporaryDirectory() as tmp:
    bad = bytearray(data)
    bad[65 * 512] = 0
    p = os.path.join(tmp, "bad.img")
    open(p, "wb").write(bad)
    code, text = boot(p)
    check("ex2 a kernel file without ELF magic: the loader says so and stops with 0x7E", code == 0x7E and "loader: the kernel file is not an ELF file" in text, (code, text))

    mach = bytearray(data)
    mach[65 * 512 + 18:65 * 512 + 20] = b"\x28\x00"          # e_machine = 40 (ARM)
    p = os.path.join(tmp, "arm.img")
    open(p, "wb").write(mach)
    code, text = boot(p)
    check("ex2 a kernel whose e_machine is ARM: 'not for x86-64', status 0x7E", code == 0x7E and "loader: the kernel is not for x86-64" in text, (code, text))

# ex3: verbose flag
with tempfile.TemporaryDirectory() as tmp:
    rc, txt = sh(f"zig build -Dkernel=../../exercises/solutions/ch17/ex3_kernel.zig --prefix {tmp}/ex3")
    check("ex3 the kernel builds", rc == 0, txt[-300:])
    img = disk_with(f"{tmp}/ex3/bin/kernel.disk", "x", f"{tmp}/ex3.img")
    c1, t1 = boot(img, "quiet")
    c2, t2 = boot(img, "verbose")
    check("ex3 without verbose: one summary line, no table", c1 == 0x10 and t1.count("kernel:   ") == 0 and "7 entries, 65023 KiB usable (verbose=false)" in t1, t1)
    check("ex3 with verbose: seven table lines", c2 == 0x10 and t2.count("kernel:   ") == 7 and "(verbose=true)" in t2, t2)

    # challenge: memsum, compared with the table the chapter's own kernel prints
    rc, txt = sh(f"zig build -Dkernel=../../exercises/solutions/ch17/challenge_memsum.zig --prefix {tmp}/ms")
    check("challenge: memsum builds", rc == 0, txt[-300:])
    img = disk_with(f"{tmp}/ms/bin/kernel.disk", "x", f"{tmp}/ms.img")
    cm, tm = boot(img)
    _, tmain = boot(disk)
    ranges = [(int(a, 16), int(b, 16), k) for a, b, k in re.findall(r"kernel:   ([0-9a-f]{8}) \+([0-9a-f]{8}) (.+)", tmain)]
    usable = [r for r in ranges if r[2] == "usable"]
    want_kib = sum(r[1] for r in usable) // 1024
    want_hi = max(r[0] + r[1] - 1 for r in usable)
    check("challenge: the usable total and the highest usable address match the chapter kernel's table",
          cm == 0x10 and f"memsum: usable: {len(usable)} ranges, {want_kib} KiB" in tm and f"memsum: highest usable address {want_hi:x}" in tm, (tm, ranges))
    # an independent source: SeaBIOS's own log says the machine has 64 MiB of RAM
    bios = subprocess.run(["qemu-system-x86_64", "-accel", "tcg", "-m", "64", "-display", "none", "-serial", "none", "-chardev", f"file,id=d,path={tmp}/b.log", "-device", "isa-debugcon,iobase=0x402,chardev=d", "-device", "isa-debug-exit,iobase=0xf4,iosize=0x04", "-drive", f"format=raw,file={disk},snapshot=on", "-no-reboot"], stdin=subprocess.DEVNULL, capture_output=True, timeout=120)
    log = open(f"{tmp}/b.log", errors="replace").read()
    check("challenge: SeaBIOS's log agrees that the RAM is 64 MiB", "addr 0x0000000000000000 len 0x0000000004000000 [RAM]" in log)

# ex4: the segment check
rc, txt = sh(f"zig test ex4_elfcheck.zig", cwd=HERE)
check("ex4 zig test: the segment check", rc == 0 and "All 3 tests passed" in txt, txt)

# ex5: the boot information from gdb
out = qemu_boot.gdb(disk, os.path.join(HERE, "ex5.gdb"), 19611)
check("ex5 gdb shows the boot information", "mmap_count = 0x7" in out and 'cmdline = 0x7000' in out and '"scenario=hello"' in out and "kernel_phys_start = 0x100000" in out, out)

# doc: the SDM's order of steps for entering IA-32e mode vs entry.s
rc, page = sh(f"pdftotext -f 3531 -l 3531 -layout ../../../reference/manuals/vendor/intel-sdm.pdf -", cwd=CH, timeout=300)
want = ["CR0.PG = 0", "CR4.PAE = 1", "Load CR3", "IA32_EFER.LME = 1", "CR0.PG = 1"]
pos = [page.find(w) for w in want]
check("doc: the SDM (page 3531, section 12.8.5) lists the five steps in this order", rc == 0 and all(p >= 0 for p in pos) and pos == sorted(pos), pos)
entry = open(os.path.join(CH, "boot/entry.s")).read()
marks = [entry.find(m) for m in ["or    eax, 0x20", "mov   cr3, eax", "or    eax, 0x100", "or    eax, 0x80000000"]]
check("doc: entry.s does PAE, CR3, EFER.LME, paging, in the SDM's order (paging was still off)", all(m >= 0 for m in marks) and marks == sorted(marks), marks)

def pdf(page):
    rc, t = sh(f"pdftotext -f {page} -l {page} -layout ../../../reference/manuals/vendor/uefi-2.11.pdf -", cwd=CH, timeout=300)
    return re.sub(r"\s+", " ", t)


check("doc: UEFI 2.11 page 244 says the MapKey identifies the current memory map", "On success a MapKey is returned that identifies the current memory map" in pdf(244))
check("doc: UEFI 2.11 page 288 says a wrong MapKey makes ExitBootServices return EFI_INVALID_PARAMETER", "MapKey value is incorrect" in pdf(288) and "returns EFI_INVALID_PARAMETER" in pdf(288))

# UEFI and the unit tests
rc, text = sh("python3 -I uefi_boot.py zig-out/bin/bootx64.efi")
check("uefi: the Zig application prints its three lines", rc == 0 and "uefi: hello from a Zig UEFI application" in text and "KiB conventional" in text and "uefi: shutting down" in text, text)
rc, txt = sh("zig test src/cmdline.zig")
check("unit tests: cmdline.get", rc == 0 and "All 1 tests passed" in txt, txt)

print("pass" if fails == 0 else f"{fails} FAILED")
sys.exit(1 if fails else 0)
