#!/usr/bin/env python3
"""test_guests.py - the chapter's tests of the guests and the host tools.

1. every guest's serial output equals expected/NAME.expected (and QEMU's exit status says the guest finished);
2. the PCI list the `pci` guest found by itself equals the list QEMU's monitor gives for the same machine;
3. pcilist (host) agrees with lspci about which devices this machine has, and ioprobe's answers are the ones an ordinary user gets;
4. the controls: a guest built with SSE fails, a machine without the EDU device is noticed, and the comparison itself rejects a wrong text.
Expected files are for QEMU 10.2.1 with SeaBIOS; `python3 test_guests.py --update` rewrites them (read the diff before committing)."""
import os, re, subprocess, sys, shutil
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import qrun

HERE = qrun.HERE
fails = 0


def check(ok, what):
    global fails
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok: fails += 1


def expected(name):
    return open(os.path.join(HERE, "expected", name + ".expected")).read()


def save(name, text):
    os.makedirs(os.path.join(HERE, "expected"), exist_ok=True)
    open(os.path.join(HERE, "expected", name + ".expected"), "w").write(text)


def same(got, want):
    return got == want


update = "--update" in sys.argv

# 1. the guests
for g in ("ports", "edu"):
    text, status = qrun.run(g)
    if update: save(g, text)
    check(status == 1, f"{g}: left through the exit device with code 0 (QEMU status {status})")
    check(same(text, expected(g)), f"{g}: serial output equals expected/{g}.expected")

# 2. the PCI scan against the monitor
text, ids = qrun.monitor_info_pci("pci", "guest pci: done")
if update: save("pci", text)
check(same(text, expected("pci")), "pci: serial output equals expected/pci.expected")
mine = re.findall(r"^\d\d:\d\d\.\d ([0-9a-f]{4}:[0-9a-f]{4}) ", text, re.M)
check(mine == ids and len(ids) == 7, f"pci: the guest found the same {len(ids)} functions as QEMU's `info pci`, in the same order")

# 3. the host tools
pl = subprocess.run([os.path.join(HERE, "zig-out/bin/pcilist")], capture_output=True, text=True).stdout
mine = sorted(re.findall(r"^(\S+) ([0-9a-f]{4}:[0-9a-f]{4}) ", pl, re.M))
if shutil.which("lspci"):
    lp = subprocess.run(["lspci", "-n", "-D"], capture_output=True, text=True).stdout
    theirs = sorted((m[0], m[1]) for m in re.findall(r"^(\S+) \S+ ([0-9a-f]{4}:[0-9a-f]{4})", lp, re.M))
    check(mine == theirs and len(mine) > 0, f"pcilist lists the same {len(mine)} devices as lspci -n -D")
else:
    check(len(mine) > 0, "pcilist lists devices (lspci is not installed: no comparison)")
io = subprocess.run([os.path.join(HERE, "zig-out/bin/ioprobe")], capture_output=True, text=True).stdout
if "uid 0\n" in io:
    print("skip  ioprobe: running as root, the answers differ")
else:
    check("ioperm(0x3f8, 8, 1): EPERM" in io and "iopl(3): EPERM" in io, "ioprobe: ioperm and iopl are refused (EPERM) for an ordinary user")
    check("/dev/mem, O_RDONLY): EACCES" in io, "ioprobe: /dev/mem is refused (EACCES)")
    check("read 64 bytes of 256 requested" in io, "ioprobe: sysfs gives an ordinary user only the 64-byte header")

# 4. the controls
text, status = qrun.run("edu", devices=[])
check(status == 3 and "no EDU device found" in text, "control: with no EDU device the guest says so and exits with code 1")
text, status = qrun.run("edu_sse")
check(status != 1 and not same(text, expected("edu")), "control: the guest built with SSE does not finish")
log = "/tmp/ch19_sse.log"
subprocess.run(qrun.command("edu_sse", "null", ["-d", "int", "-D", log]), capture_output=True, timeout=60)
lg = open(log).read()
m = re.search(r"v=06 e=0000 i=0 cpl=0 IP=0008:0000000000([0-9a-f]+)", lg)
dis = subprocess.run(["llvm-objdump", "-d", "--no-show-raw-insn", os.path.join(HERE, "zig-out/bin/edu_sse.elf")], capture_output=True, text=True).stdout
line = next((l for l in dis.split("\n") if m and l.strip().startswith(m.group(1) + ":")), "")
check(bool(m) and "xmm" in line, "control: it stops on an invalid-opcode exception (vector 6) at an instruction that uses an xmm register")
os.unlink(log)
check(not same(text.replace("up", "UP"), expected("edu")) and same(expected("edu"), expected("edu")), "control: the comparison rejects a text that differs")

sys.exit(1 if fails else 0)
