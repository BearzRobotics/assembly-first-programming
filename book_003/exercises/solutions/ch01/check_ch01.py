#!/usr/bin/env python3
"""Re-derives every answer of Chapter 1's exercises from the chapter's programs (run `make` in the chapter first).
Usage: python3 -I check_ch01.py      Needs Zig 0.17.1, strace, readelf. Prints `pass  ...` per check; exit status 1 on a failure."""
import os, re, subprocess, sys, tempfile, gzip, math
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "01-what-is-systems-programming")
BIN = os.path.join(CH, "zig-out", "bin")
failed = 0

def check(name, ok, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + name + ((": " + detail) if detail and not ok else ""))
    failed += not ok

def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=300, **kw)

def trace(args, cwd=None):
    r = run([os.path.join(CH, "trace.sh"), "names"] + args, cwd=cwd)
    return r.stdout.split()

tmp = tempfile.mkdtemp(prefix="ch01.")
def build(src, name, extra=()):
    exe = os.path.join(tmp, name)
    r = run(["zig", "build-exe", os.path.join(HERE, src), "-femit-bin=" + exe, "--cache-dir", os.path.join(tmp, "c")] + list(extra), cwd=tmp)
    if r.returncode: print(r.stderr); sys.exit("build failed: " + src)
    return exe

# ex1: only `write` is the program's own call; the rest is the loader and the runtime
libc, raw = trace([BIN + "/hello_libc"]), trace([BIN + "/hello_raw"])
check("ex1: hello_libc opens libraries (openat) before its only write", "openat" in libc and libc.count("write") == 1 and libc.index("openat") < libc.index("write"))
check("ex1: hello_raw never calls openat, and its calls are a subset of what the Debug runtime needs", "openat" not in raw and raw[-2:] == ["write", "exit_group"])
# ex2: the naive guess is ceil(1000 / N); the measured answer is ceil(1000 / (N + 1)) for N < 1000, because a full buffer is
# drained TOGETHER with the byte that did not fit (one vectored write of N + 1 bytes)
def expected(n): return 1 if n >= 1000 else math.ceil(1000 / (n + 1))
for n in (1, 10, 64, 500, 999, 1000):
    exe = build("ex2_chunks.zig", "chunks")
    names = trace([exe, str(n)])
    writes = sum(1 for x in names if x in ("write", "pwritev", "writev", "pwrite64"))
    check(f"ex2: buffer {n} -> {expected(n)} write calls", writes == expected(n), f"got {writes}")
# ex3: the leak and its fix
r = run(["sh", "-c", f"ulimit -n 16; {BIN}/fdleak"])
check("ex3: ulimit -n 16 leaves 13 opens (3 descriptors are stdin, stdout, stderr)", r.stdout.strip() == "opened 13 files, then MFILE", r.stdout)
r = run([build("ex3_fdfixed.zig", "fdfixed")])
check("ex3: closing each file removes the limit", r.stdout.strip() == "opened and closed 100000 files")
# ex4: the target of each build, from readelf (ELF) and file (PE)
r = run([os.path.join(CH, "cross.sh")])
got = dict(l.split(None, 1) for l in r.stdout.splitlines())
check("ex4: four targets, four formats", "x86-64" in got["x86_64-linux"] and "aarch64" in got["aarch64-linux"] and "RISC-V" in got["riscv64-linux"] and got["x86_64-windows"].startswith("PE32+"), str(got))
# ex5: ENOENT is 2: the kernel says -2, libc says -1 and errno 2
r = run([build("ex5_errshape2.zig", "errshape2", ["-lc"])])
check("ex5: raw -2, libc -1 with errno 2 (NOENT)", r.stdout == "raw system call returned -2\nC library returned -1, errno 2 (NOENT)\n", r.stdout + r.stderr)
# challenge: bytecount, fewer than 64 system calls on 1 MiB
data = os.path.join(tmp, "mib.bin")
open(data, "wb").write(os.urandom(1 << 20))
exe = build("challenge_bytecount.zig", "bytecount")
r = run([exe, data])
check("challenge: bytecount prints 1048576", r.stdout.strip() == "1048576", r.stdout + r.stderr)
n = int(run([os.path.join(CH, "trace.sh"), "count", exe, data]).stdout)
check("challenge: fewer than 64 system calls", n < 64, str(n))
# doc: x86-64 passes the 4th argument in r10
man = gzip.open("/usr/share/man/man2/syscall.2.gz", "rt").read()
check("doc: syscall(2) lists x86-64 as rdi rsi rdx r10 r8 r9", re.search(r"^x86-64\trdi\trsi\trdx\tr10\tr8\tr9", man, re.M) is not None)
open(os.path.join(tmp, "data.txt"), "w").write("0123456789\n")
r = run([build("doc_r10.zig", "docr10")], cwd=tmp)
check("doc: pread64 with the offset in r10 reads byte '3'", r.stdout == "pread64 returned 1, byte '3'\n", r.stdout + r.stderr)
sys.exit(1 if failed else 0)
