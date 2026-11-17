#!/usr/bin/env python3
"""check_ch12.py: re-derive the answers of Chapter 12's exercises. Run `make` in book_003/chapters/12-device-interfaces first."""
import os, re, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "../../../chapters/12-device-interfaces"))
fails = 0

def run(*a):
    p = subprocess.run(a, capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr

def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "\n    " + str(detail)[:500]))
    fails += 0 if ok else 1

subprocess.run(["zig", "build"], cwd=HERE, check=True)
BIN = os.path.join(HERE, "zig-out/bin/")
os.chdir(CH)
B = "./zig-out/bin/"
subprocess.run([sys.executable, "make_fixture.py", "out/fixture"], check=True)

# ex1
rc, out, _ = run(B + "devnode", "--known")
check("ex1: the seven documented numbers hold on this machine", rc == 0 and out.count("as documented") == 7, out)
proc = open("/proc/devices").read()
check("ex1: /proc/devices lists 1 mem, 5 /dev/tty and 136 pts", all(re.search(rx, proc, re.M) for rx in (r"^\s*1 mem$", r"^\s*5 /dev/tty$", r"^\s*136 pts$")), proc[:300])

# ex2
rc, out, err = run(BIN + "ex2_diskfull", "/dev/full")
check("ex2: a write to /dev/full is reported on stderr and exits 1", rc == 1 and err.strip() == "write failed: ENOSPC", (rc, err))
rc, out, err = run(BIN + "ex2_diskfull", "/dev/null")
check("ex2: and the same program succeeds on /dev/null", rc == 0 and err == "")

# ex3
rc, out, _ = run(BIN + "ex3_ptywin")
check("ex3: a 30x100 window set on the master is read back on the slave", out.strip() == "30x100", out)

# ex4
rc, out, _ = run(BIN + "ex4_blocksize", "out/fixture")
check("ex4: logical and physical block sizes of the fixture", out.splitlines() == ["nvme0n1 512 512", "sr0 2048 2048", "vda 512 4096"], out)
sizes_ok = True
for name in os.listdir("/sys/block"):
    try:
        l = int(open(f"/sys/block/{name}/queue/logical_block_size").read())
        sizes_ok &= l in (512, 1024, 2048, 4096)
    except OSError:
        pass
check("ex4: on this machine too the logical block size of every device is 512, 1024, 2048 or 4096", sizes_ok)

# ex5: matrix of owner-class files
tmp = tempfile.mkdtemp(dir="out")
rows = {}
for mode in (0o000, 0o200, 0o400, 0o600, 0o040, 0o004):
    p = f"{tmp}/m{mode:04o}"
    open(p, "w").write("x"); os.chmod(p, mode)
    rc, out, _ = run(B + "devperm", p)
    r = re.search(r"read:\s+mode bits say (\w+).*kernel says (\w+)", out); w = re.search(r"write: mode bits say (\w+).*kernel says (\w+)", out)
    rows[mode] = (r.group(1), w.group(1), r.group(2), w.group(2))
if os.geteuid() == 0:
    check("ex5: (running as root: every access is allowed, the table is for ordinary users)", True)
else:
    want = {0o000: ("no", "no"), 0o200: ("no", "yes"), 0o400: ("yes", "no"), 0o600: ("yes", "yes"), 0o040: ("no", "no"), 0o004: ("no", "no")}
    check("ex5: the table of ex5-answer.md, by mode bits and by the kernel", all(rows[m][:2] == want[m] and rows[m][2:] == want[m] for m in want), rows)
for m in rows: os.chmod(f"{tmp}/m{m:04o}", 0o600)
shutil.rmtree(tmp)
rc, out, _ = run(B + "devperm", "/etc/passwd", "/dev/null", "/dev/zero")
check("ex5: for /etc/passwd, /dev/null and /dev/zero (decided by the other bits) the two answers agree", "the answers differ" not in out, out)

# ex6: kernel and udev
if shutil.which("udevadm"):
    name = sorted(os.listdir("/sys/block"))[-1]
    rc, kern, _ = run(B + "sysview", "uevent", name)
    rc, ud, _ = run("udevadm", "info", "-q", "property", "-n", f"/dev/{name}")
    k = dict(re.findall(r"^(\w+)\s+= (.*)$", kern, re.M)); u = dict(re.findall(r"^(\w+)=(.*)$", ud, re.M))
    check(f"ex6: for {name} the kernel and udev agree on MAJOR, MINOR and DEVTYPE", all(k[x] == u[x] for x in ("MAJOR", "MINOR", "DEVTYPE")), (k, list(u)[:8]))
    check("ex6: udev's DEVNAME is the kernel's with /dev/ in front, and udev adds properties of its own", u.get("DEVNAME") == "/dev/" + k["DEVNAME"] and len(u) > len(k), (k, u.get("DEVNAME")))
else:
    print("skip  ex6: udevadm is not installed")

# challenge: devwatch against a copy of the fixture
fx = "out/fixture-watch"
shutil.rmtree(fx, ignore_errors=True); shutil.copytree("out/fixture", fx)
p = subprocess.Popen([BIN + "challenge_devwatch", fx, "10", "100"], stdout=subprocess.PIPE, text=True)
time.sleep(0.35); os.makedirs(f"{fx}/sys/block/vdb")
time.sleep(0.25); shutil.rmtree(f"{fx}/sys/block/sr0")
out, _ = p.communicate(timeout=30)
check("challenge: devwatch reports the device that appeared and the one that disappeared, once each", out.splitlines() == ["watching 3 devices", "added vdb", "removed sr0"], out)

# doc
if shutil.which("man"):
    for page, text in (("null", "end of file"), ("full", "ENOSPC")):
        rc, out, _ = run("man", "4", page)
        out = re.sub(r".\x08", "", out)
        check(f"doc: man 4 {page} says what the program printed ({text})", text in out, out[:200])
else:
    print("skip  doc: man is not installed")
sys.exit(1 if fails else 0)
