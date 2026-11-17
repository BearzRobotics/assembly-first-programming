#!/usr/bin/env python3
"""check_ch16.py - re-derive the answers of Chapter 16's exercises (run `make` in the chapter first)."""
import os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "16-understanding-the-boot-process"))
sys.path.insert(0, CH)
import qemu_lab

fails = 0


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else f"  ({detail})"))
    fails += 0 if ok else 1


def sh(cmd, cwd=CH, timeout=600):
    p = subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    return p.returncode, p.stdout + p.stderr


def pdf_page(n):
    rc, t = sh(f"pdftotext -f {n} -l {n} -layout ../../../reference/manuals/vendor/intel-sdm.pdf -", timeout=300)
    return t


hello = os.path.join(CH, "out/hello.bin")
code = open(hello, "rb").read()

# ex1: the reset vector
out = qemu_lab.gdb(hello, os.path.join(CH, "reset.gdb"), 19501)
check("ex1 at reset rip=0xfff0, cs=0xf000", re.search(r"rip\s+0xfff0", out) and re.search(r"cs\s+0xf000", out), out)
m = re.search(r"0xfffffff0:\t((?:0x[0-9a-f]{2}\t?){5})", out)
bytes5 = bytes(int(x, 16) for x in m.group(1).split()) if m else b""
with tempfile.NamedTemporaryFile(suffix=".bin") as f:
    f.write(bytes5)
    f.flush()
    dis = subprocess.run(["objdump", "-D", "-b", "binary", "-m", "i8086", "-M", "intel", f.name], capture_output=True).stdout.decode()
check("ex1 the five bytes at 0xfffffff0 are a far jump to f000:e05b", bytes5 == bytes.fromhex("ea5be000f0") and re.search(r"jmp\s+0xf000:0xe05b", dis), (bytes5.hex(), dis))
check("ex1 its target is the linear address 0xf000*16 + 0xe05b = 0xfe05b", 0xF000 * 16 + 0xE05B == 0xFE05B)

# ex2: the boot sector as the BIOS leaves it
out = qemu_lab.gdb(hello, os.path.join(CH, "bootsector.gdb"), 19502)
check("ex2 at 0x7c00: cs=0, dl=0x80 (the BIOS passes the boot drive), the sector's own bytes are there", re.search(r"cs\s+0x0\b", out) and "$1 = 0x80" in out and re.search(r"0x7c00:\t" + r"\t".join("0x%02x" % b for b in code[:8]), out) and "0x7dfe:\t0x55\t0xaa" in out, out)

# ex3: no signature
d = bytearray(code)
d[511] = 0
with tempfile.TemporaryDirectory() as tmp:
    p = os.path.join(tmp, "nosig.bin")
    open(p, "wb").write(d)
    log = qemu_lab.bios_log(p, 25)
check("ex3 without 55 AA the BIOS does not boot it: 'No bootable device', and never prints 'Booting from 0000:7c00'", "No bootable device." in log and "Booting from 0000:7c00" not in log, log[-300:])
log_ok = qemu_lab.bios_log(hello)
check("ex3 with 55 AA: 'Booting from Hard Disk...' then 'Booting from 0000:7c00'", "Booting from Hard Disk..." in log_ok and "Booting from 0000:7c00" in log_ok)

# ex4: a third image, compared with sfdisk
with tempfile.TemporaryDirectory() as tmp:
    img = os.path.join(tmp, "three.img")
    sh(f"truncate -s 16M {img}")
    script = "label: dos\nlabel-id: 0x0badc0de\nstart=2048, size=2048, type=83\nstart=4096, size=2048, type=82\nstart=8192, size=4096, type=83, bootable\n"
    subprocess.run(["sfdisk", "-q", img], input=script, text=True, check=True, capture_output=True)
    rc, mine = sh(f"zig-out/bin/diskinfo {img}")
    rc, theirs = sh(f"sfdisk -d {img}")
    want = re.findall(r"start=\s*(\d+), size=\s*(\d+), type=(\w+)(, bootable)?", theirs)
    got = re.findall(r"MBR partition \d: type (\w\w)( active)? first (\d+) sectors (\d+)", mine)
    ok = len(want) == len(got) == 3 and all(int(w[0]) == int(g[2]) and int(w[1]) == int(g[3]) and int(w[2], 16) == int(g[0], 16) and bool(w[3]) == bool(g[1]) for w, g in zip(want, got))
    check("ex4 diskinfo agrees with sfdisk -d on a three-partition MBR (type 0x82 swap, one bootable)", ok and "MBR disk id: 0badc0de" in mine, (mine, theirs))

# ex5: isProtective
rc, txt = sh(f"zig test --dep parts -Mroot=ex5_test.zig -Mparts=../../../chapters/16-understanding-the-boot-process/src/parts.zig", cwd=HERE)
check("ex5 zig test: isProtective", rc == 0 and "All 4 tests passed" in txt, txt)

# ex6: what is inside the initramfs
rc, lst = sh("gzip -dc out/initramfs.cpio.gz | cpio -tv 2>/dev/null")
size = os.path.getsize(os.path.join(CH, "zig-out/bin/init"))
check("ex6 the archive holds one file, `init`, whose size is the size of zig-out/bin/init", rc == 0 and re.search(rf"\binit\b", lst) and str(size) in lst and lst.count("\n") == 1, lst)

# challenge: the hybrid image
rc, info = sh("zig-out/bin/diskinfo out/mystery.img")
st, text = qemu_lab.boot(os.path.join(CH, "out/mystery.img"))
check("challenge: a BIOS boots it (prints the line, exit code 16): the first 440 bytes are code", text == "hello from the boot sector\r\n".replace("\r\n", "\n") and qemu_lab.exit_code(st) == 16, text)
check("challenge: and it is a protective-MBR GPT disk with two partitions (ESP and root): UEFI sees them", "MBR partition 1: type ee" in info and 'name "ESP"' in info and 'name "root"' in info and info.count("GPT partition") == 2, info)

# doc: the reset state in the SDM
page = pdf_page(3522) + pdf_page(3523)
check("doc: SDM Table 12-1 says EIP = 0000FFF0H and CS selector F000H, base FFFF0000H", "0000FFF0H" in page and "Selector = F000H" in page and "Base = FFFF0000H" in page, page[:200])
check("doc: base FFFF0000H + EIP 0xFFF0 = 0xFFFFFFF0, the address where gdb read the far jump", 0xFFFF0000 + 0xFFF0 == 0xFFFFFFF0)

rc, p169 = sh("pdftotext -f 169 -l 169 -layout ../../../reference/manuals/vendor/uefi-2.11.pdf -", timeout=300)
p169 = re.sub(r"\s+", " ", p169)
check("doc: UEFI 2.11 page 169 gives the fallback path \\EFI\\BOOT\\BOOT{machine type short-name}.EFI and BOOTx64.EFI / BOOTAA64.EFI", "\\EFI\\BOOT\\BOOT{machine type short-name}.EFI" in p169 and "BOOTx64.EFI" in p169 and "BOOTAA64.EFI" in p169, p169[:200])

# the UEFI lab and the initramfs lab
rc, text = sh("python3 -I uefi_boot.py zig-out/bin/bootx64.efi")
check("uefi: the firmware's boot manager loads our application and it prints its line", "BdsDxe: starting Boot0002" in text and "uefi: the firmware ran this program" in text, text)
rc, text = sh("./initramfs.sh 2>/dev/null")
check("initramfs: /init prints four lines (a real run when /boot/vmlinuz is readable, the stored transcript otherwise)", rc == 0 and text.startswith("init: hello from user space, pid 1\n") and text.rstrip().endswith("init: powering off"), text)

print("pass" if fails == 0 else f"{fails} FAILED")
sys.exit(1 if fails else 0)
