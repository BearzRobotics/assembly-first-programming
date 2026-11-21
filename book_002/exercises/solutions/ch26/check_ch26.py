#!/usr/bin/env python3
"""check_ch26.py - re-derive the answers to the Chapter 26 exercises from the built samples (run from anywhere; builds the chapter first).
Needs: avr-gcc, clang, ld.lld, mksquashfs/unsquashfs, qemu-system-avr, qemu-system-riscv64, binwalk, Ghidra (for two checks)."""
import itertools, os, re, shutil, struct, subprocess, sys, tempfile, zlib, gzip

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "26-firmware-and-embedded-reverse-engineering"))
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(cmd, **k):
    return subprocess.run(cmd, capture_output=True, text=True, cwd=CH, **k)


subprocess.run(["make", "-s", "-C", CH], check=True, capture_output=True)
O = lambda n: os.path.join(CH, "out", n)
rd = lambda p: open(p, "rb").read()
tmp = tempfile.mkdtemp()

# ---- ex1: the architectures of the three nameless files
u1, u2, u3 = (rd(O(f"unknown-{i}.bin")) for i in (1, 2, 3))
sp, reset = struct.unpack("<II", u1[:8])
check(0x20000000 <= sp < 0x20100000 and reset & 1 and 0x08000000 <= reset < 0x08100000,
      "ex1: unknown-1 starts with a Cortex-M vector table (SP 0x%x, reset 0x%x with the Thumb bit)" % (sp, reset))
check(all(u3[i:i + 2] == b"\x0c\x94" for i in range(0, 16, 4)), "ex1: unknown-3 starts with AVR jmp instructions (0c 94) every 4 bytes")
check(all(u2[i] & 3 == 3 for i in range(0, 32, 4)) and u2[0] & 0x7f == 0x37,
      "ex1: unknown-2 is 32-bit RISC-V words (low bits 11), the first one `lui`")
dis = run([os.path.join(CH, "rawdis.sh"), "riscv64", O("unknown-2.bin"), "0x80000000", "+m"]).stdout
check(re.search(r"lui\s+sp", dis) is not None and re.search(r"sd\s+ra", dis) is not None, "ex1: unknown-2 disassembled as RISC-V shows a stack setup and a prologue (sd ra)")
check(rd(O("unknown-1.bin")) == rd(O("cm_fw.bin")) and u2 == rd(O("rv_boot.bin")) and u3 == rd(O("avr_fw.bin")), "ex1: the key (1 Cortex-M, 2 RISC-V, 3 AVR) matches the build")

# ---- ex2, ex3: the file system and the configuration
img = rd(O("device.img"))
magic, major, minor, total, toff, count, _, csum = struct.unpack_from("<8sHHIIIII", img, 0)
secs = {}
for i in range(count):
    n, off, ln = struct.unpack_from("<8sII", img, toff + 16 * i)
    secs[n.rstrip(b"\0").decode()] = img[off:off + ln]
check(magic == b"ACMEFW1\0" and (major, minor) == (1, 2) and total == len(img) and sum(img[:28]) == csum, "ex6/§26.4: header fields and checksum parse")
sq = os.path.join(tmp, "r.sqsh"); open(sq, "wb").write(secs["rootfs"])
d = os.path.join(tmp, "root")
subprocess.run(["unsquashfs", "-no-progress", "-d", d, sq], check=True, capture_output=True)
hits = [os.path.relpath(os.path.join(r, f), d) for r, _, fs in os.walk(d) for f in fs if b"cleartext" in rd(os.path.join(r, f))]
check(hits == ["etc/shadow-ish"], "ex2: the secret is in etc/shadow-ish: %s" % hits)
check(rd(os.path.join(d, "etc/shadow-ish")).startswith(b"operator:"), "ex2: it belongs to the account operator")
conf = zlib.decompress(secs["config"]).decode()
check("debug_uart=disabled" in conf and "service_pin=4711" in conf, "ex3: debug_uart=disabled, service_pin=4711")
check(b"service-code=4711" in rd(O("avr_fw.bin")), "ex3: the number 4711 is also in the AVR firmware's string service-code=4711")

# ---- ex4: the baud rate, from the binary only
dis = run(["avr-objdump", "-D", "-b", "binary", "-m", "avr:5", O("avr_fw.bin")]).stdout
lines = [l for l in dis.splitlines() if re.match(r"\s+[0-9a-f]+:\t", l)]
before_banner = []
for l in lines:
    if int(l.split(":")[0], 16) < 0xca: continue          # main starts at 0xca (after the vector table and the C start-up code)
    m = re.search(r"sts\t0x([0-9A-Fa-f]{4})", l)
    if m: before_banner.append(int(m.group(1), 16))
    if "call" in l or "rcall" in l: break
check(before_banner == [0xc5, 0xc4, 0xc1], "ex4: main stores to 0xc5 (UBRR0H), 0xc4 (UBRR0L) and 0xc1 (UCSR0B) before the first call: %s" % [hex(x) for x in before_banner])
check(any("ldi\tr24, 0x67" in l for l in lines), "ex4: UBRR0L is loaded with 0x67 = 103")
check(round(16e6 / (16 * (103 + 1))) == 9615 and abs(9615 / 9600 - 1) < 0.002, "ex4: 16 MHz gives 9615 baud, within 0.2% of 9600")

# ---- ex5: the key check of the Cortex-M code
dis = run(["llvm-objdump", "-d", "--triple=thumbv7m", O("cm_fw.elf")]).stdout
body = dis[dis.index("<key_ok>"):dis.index("<reset_handler>")]
lo = int(re.search(r"movw\tr0, #(0x[0-9a-f]+)", body).group(1), 16); hi = int(re.search(r"movt\tr0, #(0x[0-9a-f]+)", body).group(1), 16)
target = (-(hi << 16 | lo)) & 0xffffffff
seed = int(re.search(r"movw\tr1, #(0x[0-9a-f]+)", body).group(1), 16)
check(target == 0x507195e6 and seed == 0x1505 and "ror #27" in body, "ex5: key_ok adds 0xaf8e6a1a and tests for zero: h must be 0x%08x; seed 0x%x, rotate by 5 (ror #27)" % (target, seed))
def h(k):
    x = seed
    for c in k: x = (((x << 5) | (x >> 27)) & 0xffffffff) + c & 0xffffffff
    return x
sol = [bytes(k).decode() for k in itertools.product(range(65, 91), repeat=4) if h(bytes(k)) == target]
check(sol == ["ACME"], "ex5: the only four-capital-letter key is %s" % sol)

# ---- ex6: flip a bit in the header, boot it, fix the checksum, boot it again
def boot(image):
    p = os.path.join(tmp, "i.img"); open(p, "wb").write(image)
    r = subprocess.run(["timeout", "60", "qemu-system-riscv64", "-machine", "virt", "-nographic", "-serial", "stdio", "-monitor", "none", "-display", "none",
                        "-bios", "none", "-kernel", O("rv_boot.elf"), "-device", f"loader,file={p},addr=0x80100000"], capture_output=True, text=True, stdin=subprocess.DEVNULL)
    return r.stdout
good = boot(img)
check("image version 1.2" in good and good.rstrip().endswith("boot ok"), "ex6: the unmodified image boots")
flipped = bytearray(img); flipped[10] ^= 1
out = boot(bytes(flipped))
check("bad header checksum" in out and "boot ok" not in out, "ex6: one flipped bit in the header: the loader says 'bad header checksum'")
flipped[28:32] = struct.pack("<I", sum(flipped[:28]))
out = boot(bytes(flipped))
check("image version 1.3" in out and out.rstrip().endswith("boot ok"), "ex6: with the checksum repaired, it boots and reports version 1.3")

# ---- the independent challenge: the second vendor's image
sys.path.insert(0, HERE)
import challenge_solution
f = challenge_solution.analyse(rd(O("device2.img")))
check(f["magic"] == b"NOVA" and f["byteorder"] == "big" and f["version"] == (4, 2) and f["kinds"] == [1, 2, 3], "challenge: magic NOVA, big-endian, version 4.2, three sections of kinds 1 2 3")
check(f["code_arch"] == "AVR" and f["password"] == "ember-37", "challenge: code is AVR (jmp table); the maintenance password is %r" % f["password"])
check(f["key"] == 90, "challenge: the data section is XORed with 90 (thirty times the three table entries, as the release notes say)")

# ---- the documentation exercise
hdr = rd("/usr/lib/avr/include/avr/iom328p.h").decode()
check(re.search(r"#define UDR0 _SFR_MEM8\(0xC6\)", hdr) is not None and "sts\t0x00C6" in run(["avr-objdump", "-D", "-b", "binary", "-m", "avr:5", O("avr_fw.bin")]).stdout, "doc 1: UDR0 is 0xC6 in the header and in the firmware's stores")
sys.path.insert(0, os.path.join(CH, "..", "..", "..", "book_001", "chapters", "30-riscv"))
dt = subprocess.run([sys.executable, "-I", os.path.join(CH, "..", "..", "..", "book_001", "chapters", "30-riscv", "dtb.py")], capture_output=True, text=True).stdout
check(re.search(r"serial@10000000|uart@10000000", dt) is not None, "doc 3: the virt machine's serial port is at 0x10000000 (device tree)")
check(re.search(r"lui\s+a0, 0x10000\n", run([os.path.join(CH, "rawdis.sh"), "riscv64", O("rv_boot.bin"), "0x80000000", "+m"]).stdout) is not None, "doc 3: the boot loader builds the address 0x10000000 with lui a0, 0x10000")

shutil.rmtree(tmp)
print("ALL PASS" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
