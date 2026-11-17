#!/usr/bin/env python3
"""check_ch26.py - build and run the Chapter 26 solutions and compare with the expected results (run `make` in the chapter first)."""
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "26-systems-security")
BIN = os.path.join(CH, "zig-out", "bin")
failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:600])


def sh(cmd, **kw):
    kw.setdefault("timeout", 300)
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, **kw)


def nocore():
    import resource
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))


work = tempfile.mkdtemp(prefix="ch26-")

# ex1
a = sh(f"{BIN}/bugs-fast oob 7").stdout
b = sh(f"{BIN}/bugs-safe oob 7").stdout
c = sh(f"{BIN}/bugs-fast oob 8").stdout
check(a == b == "admin = 0\n" and c == "admin = 1\n", "ex1: index 7 is valid in every mode, index 8 reaches admin when unchecked", (a, b, c))

# ex2: hcheck against readelf on twenty programs
progs = []
for name in sorted(os.listdir("/usr/bin")):
    p = os.path.join("/usr/bin", name)
    try:
        if os.path.isfile(p) and not os.path.islink(p) and open(p, "rb").read(4) == b"\x7fELF":
            progs.append(p)
    except OSError:
        pass
    if len(progs) == 20:
        break
agree = True
for p in progs:
    ho = sh(f"{BIN}/hcheck {p}")
    h = {l.split(":")[0]: l.split(":", 1)[1].split()[0] for l in ho.stdout.strip().split("\n") if ":" in l and l.split(":", 1)[1].split()}
    if "pie" not in h:
        agree = False
        check(False, f"ex2: hcheck failed on {p}", ho.stderr)
        continue
    hdr = sh(f"readelf -h {p}").stdout
    lw = sh(f"readelf -lW {p}").stdout
    dyn = sh(f"readelf -d {p}").stdout
    syms = sh(f"readelf -W --dyn-syms {p}").stdout
    pie = "Type:                              DYN" in hdr
    stack = [l for l in lw.split("\n") if "GNU_STACK" in l]
    nx = bool(stack) and " E " not in stack[0].replace("RWE", " E ")
    relro = "GNU_RELRO" in lw
    now = "BIND_NOW" in dyn or "FLAGS_1" in dyn and "NOW" in dyn
    full = relro and now
    canary = "__stack_chk_fail" in syms
    ok = (h["pie"] == ("yes" if pie else "no") and h["nx"] == ("yes" if nx else "no") and
          h["relro"] == ("full" if full else "partial" if relro else "none") and h["canary"] == ("yes" if canary else "no"))
    if not ok:
        agree = False
        check(False, f"ex2: hcheck and readelf disagree on {p}", (h, pie, nx, relro, now, canary))
check(agree and len(progs) == 20, "ex2: hcheck agrees with readelf on twenty programs of /usr/bin (PIE, NX, RELRO, canary)", len(progs))

# ex3: ASLR
def distinct(prog, runs=10, prefix=""):
    seen = {}
    for _ in range(runs):
        for line in sh(f"{prefix}{prog}").stdout.strip().split("\n"):
            k, v = line.split()
            seen.setdefault(k, set()).add(v)
    return {k: len(v) for k, v in seen.items()}


pie_on, pie_off = distinct(f"{BIN}/aslr-pie"), distinct(f"{BIN}/aslr-pie", prefix="setarch -R ")
non_on = distinct(f"{BIN}/aslr")
check(all(v == 10 for v in pie_on.values()) and all(v == 1 for v in pie_off.values()), "ex3: a PIE moves everything on every run; under setarch -R nothing moves", (pie_on, pie_off))
check(non_on["stack"] == 10 and non_on["mmap"] == 10 and non_on["code"] == 1 and non_on["data"] == 1, "ex3: a non-PIE moves the stack and mappings but not its code and data", non_on)

# ex4: the patch
d = os.path.join(work, "ex4")
os.makedirs(d)
shutil.copy(f"{CH}/src/sandbox.zig", d)
pr = sh(f"patch sandbox.zig < {HERE}/ex4.patch", cwd=d)
bld = sh(f"zig build-exe -O ReleaseSafe sandbox.zig --cache-dir {work}/c4 -femit-bin={d}/sandbox", cwd=d)
lst = sh(f"{d}/sandbox list").stdout
err = sh(f"{d}/sandbox errno").stdout
m = re.search(r"getpid\(\) returned (\d+)", err)
check(pr.returncode == 0 and bld.returncode == 0 and len(lst.strip().split("\n")) == 11 and m and int(m.group(1)) > 0 and "open() returned -1" in err,
      "ex4: with getpid allowed the filter has 11 instructions, getpid works and open is still refused", (pr.stderr, bld.stderr[:300], lst, err))

# ex5: symlinks inside and outside
site = os.path.join(work, "site")
os.makedirs(f"{site}/pub")
open(f"{site}/pub/index.txt", "w").write("welcome\n")
os.symlink("index.txt", f"{site}/pub/alias.txt")
os.symlink("/etc/hostname", f"{site}/pub/etc.txt")
host = open("/etc/hostname").read()
res = {}
for mode in ("naive", "safe"):
    for r in ("alias.txt", "etc.txt"):
        res[(mode, r)] = sh(f"{BIN}/serve {site}/pub {r} {mode}").stdout
check(res[("naive", "alias.txt")] == "alias.txt: welcome\n" and res[("safe", "alias.txt")] == "alias.txt: welcome\n" and
      res[("naive", "etc.txt")] == "etc.txt: " + host and res[("safe", "etc.txt")] == "etc.txt: refused (XDEV)\n",
      "ex5: a link inside is served by both, a link outside only by the naive version", res)

# ex6: the smallest crash
nocrash = True
for i in range(256):
    p = sh(f"exec {BIN}/fuzznotes v1 --hex {i:02x}", preexec_fn=nocore)
    if p.returncode != 0:
        nocrash = False
p0 = sh(f"exec {BIN}/fuzznotes v1 --hex ''", preexec_fn=nocore)
crash = sh(f"exec {BIN}/fuzznotes v1 --hex 0101", preexec_fn=nocore)
fixed = sh(f"{BIN}/fuzznotes v2 --hex 0101").stdout
check(nocrash and p0.returncode == 0 and crash.returncode == -signal.SIGABRT and "out of bounds" in crash.stderr and fixed == "error: Truncated\n",
      "ex6: no input of 0 or 1 byte crashes version 1; 0101 does; version 2 rejects it", (crash.returncode, crash.stderr[:120], fixed))

# challenge
d = os.path.join(work, "priv")
os.makedirs(d)
bld = sh(f"zig build-exe -O ReleaseSafe --dep notes -Mroot={HERE}/challenge_privsep.zig -Mnotes={CH}/src/fuzznotes.zig --cache-dir {work}/cp -femit-bin={d}/privsep", cwd=d)
open(f"{d}/ok.bin", "wb").write(bytes.fromhex("020361626300"))
open(f"{d}/bad.bin", "wb").write(bytes.fromhex("0101"))
if bld.returncode != 0:
    check(False, "challenge: builds", bld.stderr[:500])
else:
    o1 = sh(f"{d}/privsep {d}/ok.bin").stdout
    o2 = sh(f"{d}/privsep {d}/bad.bin").stdout
    o3 = sh(f"{d}/privsep {d}/ok.bin --misbehave", preexec_fn=nocore).stdout
    check(o1 == "parent: the child answered: notes: 2\n" and o2 == "parent: the child answered: rejected: Truncated\n" and
          o3 == "parent: the child was killed by signal 31 (SIGSYS); the parent is still running\n",
          "challenge: the sandboxed child parses, rejects, and is killed by SIGSYS when it misbehaves", (o1, o2, o3))

# documentation exercise
d = os.path.join(work, "doc")
os.makedirs(d)
bld = sh(f"zig build-exe -O ReleaseSafe {HERE}/doc_nnp.zig --cache-dir {work}/cd -femit-bin={d}/doc_nnp", cwd=d)
out = sh(f"{d}/doc_nnp").stdout
check(bld.returncode == 0 and out == "before: GET_NO_NEW_PRIVS = 0\nset to 1: SUCCESS\nafter: GET_NO_NEW_PRIVS = 1\nset to 0 again: INVAL\nstill: GET_NO_NEW_PRIVS = 1\nNoNewPrivs:\t1\n",
      "doc: no_new_privs can be set, cannot be cleared, is inherited and survives execve", (bld.stderr[:300], out))

shutil.rmtree(work, ignore_errors=True)
print("all passed" if not failed else f"{failed} FAILED")
sys.exit(1 if failed else 0)
