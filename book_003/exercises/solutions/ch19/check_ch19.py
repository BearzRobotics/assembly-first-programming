#!/usr/bin/env python3
"""check_ch19.py - runs every solution of chapter 19 and compares with what the answers say."""
import os, re, shutil, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "../../../chapters/19-communicating-with-hardware"))
sys.path.insert(0, CH)
import qrun

fails = 0
def check(ok, what):
    global fails
    print(("pass  " if ok else "FAIL  ") + what)
    fails += not ok

def sh(*a, **k):
    return subprocess.run(a, capture_output=True, text=True, timeout=k.get("timeout", 900), cwd=k.get("cwd", HERE))

b = sh("zig", "build", timeout=1800)
check(b.returncode == 0, "the solutions build (zig build)")

# ex1: pcilist and lspci agree
pl = sh(os.path.join(CH, "zig-out/bin/pcilist")).stdout
mine = sorted(re.findall(r"^(\S+) ([0-9a-f]{4}:[0-9a-f]{4}) ", pl, re.M))
if shutil.which("lspci"):
    lp = sh("lspci", "-n", "-D").stdout
    theirs = sorted((m[0], m[1]) for m in re.findall(r"^(\S+) \S+ ([0-9a-f]{4}:[0-9a-f]{4})", lp, re.M))
    check(mine == theirs and mine, f"ex1: pcilist and lspci list the same {len(mine)} devices")
else:
    check(bool(mine), "ex1: pcilist lists devices (no lspci to compare with)")

# ex2: ioprobe
io = sh(os.path.join(CH, "zig-out/bin/ioprobe")).stdout
if "uid 0\n" in io:
    print("skip  ex2: running as root")
else:
    ans = open(os.path.join(HERE, "ex2-answer.md")).read()
    check("EPERM" in ans and "EACCES" in ans and "ioperm(0x3f8, 8, 1): EPERM" in io and "open(/dev/mem, O_RDONLY): EACCES" in io,
          "ex2: ioprobe gives the answers of ex2-answer.md")

def run_elf(name, devices):
    cmd = qrun.command("ports", "stdio", devices=devices)
    cmd[cmd.index("-kernel") + 1] = os.path.join(HERE, "zig-out/bin", name + ".elf")
    p = subprocess.run(cmd, capture_output=True, timeout=120)
    return p.stdout.decode().replace("\r\n", "\n"), p.returncode

# ex3
t, rc = run_elf("ex3_fwcfg", [])
check(t == "fw_cfg interface revision bits: 00000003\n" and rc == 1, "ex3: fw_cfg item 1 reads 0x00000003 (traditional interface + DMA)")

# ex4 (host tests)
t = sh("zig", "build", "test", timeout=1800)
check(t.returncode == 0, "ex4: the three hand-decoded BARs agree with decodeBar")

# ex5
t, rc = run_elf("ex5_dmalimit", ["-device", "edu"])
want = ("DMA of 64 bytes: round trip intact: yes\nDMA of 4096 bytes: round trip intact: yes\n"
        "DMA of 4097 bytes: round trip intact: no\nDMA of 5000 bytes: round trip intact: no\n")
check(t == want and rc == 1, "ex5: 4096 bytes of DMA work, 4097 do not")

# ex6
os.makedirs(os.path.join(HERE, "out"), exist_ok=True)
sh("zig", "build-obj", "-O", "ReleaseSmall", "-target", "x86-freestanding", "-femit-bin=out/ex6.o", "ex6_volatile.zig")
def loop_reads(fn):
    d = sh("llvm-objdump", "-d", "--no-show-raw-insn", "--disassemble-symbols=" + fn, "out/ex6.o").stdout
    body = d.split(">:\n", 1)[1]
    return [l.split(None, 1)[1].strip() for l in body.strip().split("\n") if ":" in l]
plain, vol, atom = loop_reads("wait_plain"), loop_reads("wait_volatile"), loop_reads("wait_atomic")
check("testb\t$0x1, (%eax)" in "\n".join(plain) and any(l.startswith("jmp") for l in plain),
      "ex6: wait_plain loads the status once and then spins on a jump (the read is hoisted out of the loop)")
vtxt, atxt = "\n".join(vol), "\n".join(atom)
check(re.search(r"movl\t\(%eax\), %ecx\n\s*testb", vtxt) is not None and not any(l.startswith("jmp") for l in vol),
      "ex6: wait_volatile loads the status on every pass of the loop")
check(re.search(r"\(%e..\)", atxt) is not None and not any(l.startswith("jmp") for l in atom),
      "ex6: wait_atomic loads the status on every pass of the loop")

# challenge
qrun.DEVICES["pci"] = ["-device", "pvpanic-pci", "-device", "pci-serial", "-device", "ne2k_pci"]
text, ids = qrun.monitor_info_pci("pci", "guest pci: done")
found = re.findall(r"^00:0([234])\.0 ([0-9a-f]{4}:[0-9a-f]{4}) class ([0-9a-f]{4})", text, re.M)
check([(f[1], f[2]) for f in found] == [("1b36:0011", "0880"), ("1b36:0002", "0700"), ("10ec:8029", "0200")],
      "challenge: the scan finds 1b36:0011 (0880), 1b36:0002 (0700), 10ec:8029 (0200)")
check("BAR0 memory 32-bit base feb80000 size 10" in text and "BAR0 io 32-bit base c110 size 8" in text and "BAR0 io 32-bit base c000 size 100" in text,
      "challenge: BAR shapes: 16 bytes of memory, 8 bytes of I/O, 256 bytes of I/O")
helptxt = sh("qemu-system-x86_64", "-device", "help").stdout
check(all(re.search(r'name "%s"' % n, helptxt) for n in ("pvpanic-pci", "pci-serial", "ne2k_pci")), "challenge: the three device names exist in `-device help`")
if os.path.exists("/usr/share/misc/pci.ids"):
    ids_txt = open("/usr/share/misc/pci.ids", errors="replace").read()
    ok = re.search(r"^10ec\s+Realtek", ids_txt, re.M) and re.search(r"^1b36\s+Red Hat", ids_txt, re.M)
    check(bool(ok), "challenge: pci.ids names vendors 10ec (Realtek) and 1b36 (Red Hat)")

# documentation exercise
hdr = open("/usr/include/linux/pci_regs.h").read()
check(re.search(r"#define\s+PCI_COMMAND_MASTER\s+0x4\b", hdr) is not None, "doc: pci_regs.h defines PCI_COMMAND_MASTER as 0x4")
edu = open(os.path.join(CH, "expected/edu.expected")).read()
check("command register, memory space on: 0103" in edu and "command register, bus master on: 0107" in edu
      and "without bus mastering: round trip intact: no" in edu and "with bus mastering: round trip intact: yes" in edu,
      "doc: DMA fails with the command register at 0103 and works at 0107")
sys.exit(1 if fails else 0)
