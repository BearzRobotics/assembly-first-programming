#!/usr/bin/env python3
"""test_ch12.py: the checks of Chapter 12's programs that do not belong in the prose test (live comparisons with lsblk, with the
kernel's own access decision, and the properties of the devices)."""
import os, subprocess, sys, stat, time

B = "./zig-out/bin/"
fails = 0

def run(*a, **kw):
    p = subprocess.run(a, capture_output=True, text=True, **kw)
    return p.returncode, p.stdout, p.stderr

def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "\n" + str(detail)))
    fails += 0 if ok else 1

subprocess.run([sys.executable, "make_fixture.py", "out/fixture"], check=True)

rc, out, _ = run(B + "devnode", "--known")
check("the seven documented device numbers are what this kernel uses", rc == 0 and out.count("as documented") == 7, out)

rc, out, _ = run(B + "chardev")
check("chardev: null, zero, full, urandom behave as documented", rc == 0 and "write fails with ENOSPC" in out and "two reads of 32 bytes differ: yes" in out, out)

rc, out, _ = run(B + "ptydemo")
check("ptydemo: window size and echo", rc == 0 and "24 rows x 80 columns" in out and "echo: hi\\r\\n" in out and "0 bytes of echo waiting" in out, out)

# live block devices against lsblk: same names, same sizes, same read-only/removable flags.
# Devices come and go while the test runs (snap mounts and unmounts loop devices), so the two listings are taken again
# until they describe the same set of devices; only a difference that persists is a failure.
def listings():
    rc, out, _ = run("lsblk", "-a", "-b", "-dn", "-o", "NAME,SIZE,RO,RM")
    lsblk = {l.split()[0]: l.split()[1:] for l in out.splitlines() if len(l.split()) == 4}
    rc, out, _ = run(B + "sysview", "block")
    ours = {}
    for l in out.splitlines()[1:]:
        f = l.split()
        ours[f[0]] = [f[2], f[3], f[4]]
    return lsblk, ours
for attempt in range(8):
    lsblk, ours = listings()
    if set(ours) == set(lsblk):
        break
    time.sleep(1)
check("sysview block lists the devices lsblk lists", set(ours) == set(lsblk), (sorted(set(ours) ^ set(lsblk))))
bad = [n for n in lsblk if n in ours and ours[n] != lsblk[n]]
check("sizes, ro and removable flags equal lsblk's", not bad, bad[:3])

# MemTotal is in KiB: compare with the C library's own count of physical pages
import re as _re
pages = int(run("getconf", "_PHYS_PAGES")[1]); psize = int(run("getconf", "PAGESIZE")[1])
rc, out, _ = run(B + "sysview", "mem")
total_kib = int(_re.search(r"MemTotal\s+(\d+) KiB", out).group(1))
check("sysview mem: MemTotal agrees with getconf _PHYS_PAGES x PAGESIZE to within 1% (so the unit is 1024 bytes)", abs(total_kib * 1024 - pages * psize) < 0.01 * pages * psize, (total_kib, pages * psize // 1024))

# the access decision: owner-class files made here, plus system files of the other classes
os.makedirs("out/perm", exist_ok=True)
files = []
for mode in (0o000, 0o200, 0o400, 0o600, 0o040, 0o004):
    p = f"out/perm/m{mode:04o}"
    open(p, "w").write("x"); os.chmod(p, mode); files.append(p)
files += ["/etc/passwd", "/dev/null", "/dev/zero"]
rc, out, _ = run(B + "devperm", *files)
check("devperm: the mode-bit answer equals the kernel's for every file here", "the answers differ" not in out, out)
for p in files[:6]: os.chmod(p, 0o600)
sys.exit(1 if fails else 0)
