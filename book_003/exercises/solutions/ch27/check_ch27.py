#!/usr/bin/env python3
"""check_ch27.py - build and run the Chapter 27 solutions and compare with the expected results (builds the chapter first)."""
import hashlib
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "27-reliability-and-failure-handling"))
LIB = os.path.join(CH, "src", "lib.zig")
failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:700])


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=900, **kw)


subprocess.run(["zig", "build"], cwd=CH, check=True, capture_output=True)
work = tempfile.mkdtemp(prefix="ch27-")
KVLOG = os.path.join(CH, "zig-out", "bin", "kvlog")


def build(name):
    exe = os.path.join(work, name)
    p = sh(f"zig build-exe -O Debug --dep lib -Mroot={HERE}/{name}.zig -Mlib={LIB} -femit-bin={exe} --cache-dir {work}/cache", cwd=work)
    if p.returncode != 0:
        check(False, f"{name} builds", p.stderr)
    return exe


# ex1: every error gets a decision; the switch is exhaustive (a missing prong does not compile)
p = sh(build("ex1_classify"))
want = {"Interrupted": "retry_now", "WouldBlock": "retry_later", "NoSpace": "retry_later", "AccessDenied": "give_up", "NotFound": "give_up",
        "Exists": "give_up", "BrokenPipe": "give_up", "TooManyOpenFiles": "give_up", "IoError": "give_up", "Unexpected": "give_up",
        "BadDescriptor": "bug", "InvalidArgument": "bug"}
got = dict(l.split() for l in p.stdout.strip().split("\n"))
check(got == want, "ex1: all 12 members of sys.Error are classified", (got, p.stderr))
q = sh(f"zig build-exe -O Debug --dep lib -Mroot={HERE}/ex1_missing.zig -Mlib={LIB} -femit-bin={work}/ex1_missing --cache-dir {work}/cache")
check(q.returncode != 0 and "NoSpace" in q.stderr, "ex1: leaving out the NoSpace prong is a compile error that names NoSpace", q.stderr[:300])

# ex2: the order of defer and errdefer
p = sh(build("ex2_order"))
expect = """n = 0
  block d
  end of f
  d2
  d1
n = 1
  block e
  block d
  e1
  d1
  error.X
n = 2
  block d
  e2
  d2
  e1
  d1
  error.Y
"""
check(p.stdout == expect, "ex2: success runs defers last-in first-out; an error runs errdefers too, innermost scope first", p.stdout)

# ex3: copy 3 MB through a NON-BLOCKING pipe that is read slowly
def through_pipe(exe, args, data):
    r, w = os.pipe()
    os.set_blocking(w, False)
    src = os.path.join(work, "src.bin")
    open(src, "wb").write(data)
    p = subprocess.Popen([exe] + args, stdin=open(src, "rb"), stdout=w, stderr=subprocess.PIPE)
    os.close(w)
    got = bytearray()
    while True:
        chunk = os.read(r, 4096)
        if not chunk:
            break
        got += chunk
        if len(got) % (1 << 18) < 4096:
            time.sleep(0.001)
    p.wait(timeout=120)
    os.close(r)
    return bytes(got), p.returncode, p.stderr.read().decode()


data = random.Random(3).randbytes(3_000_000)
exe3 = build("ex3_copy")
got, rc, _ = through_pipe(exe3, [], data)
check(rc == 0 and hashlib.sha256(got).digest() == hashlib.sha256(data).digest(), "ex3: 3,000,000 bytes arrive intact through a slow non-blocking pipe", (rc, len(got)))
got, rc, err = through_pipe(exe3, ["naive"], data)
check(len(got) < len(data) or rc != 0, "ex3 control: one write() per read() loses data or fails on the same pipe", (rc, len(got), err))

# ex4: the order of the system calls of an atomic replace
exe4 = build("ex4_atomic")
d = os.path.join(work, "d4")
os.makedirs(d)
target = os.path.join(d, "config")
open(target, "w").write("old contents\n")
p = sh(f"strace -f -qq -e trace=open,openat,write,fsync,rename -o {work}/trace4 {exe4} {d} {target} {target}.tmp 'new contents'")
lines = open(f"{work}/trace4").read().split("\n")


def idx(pat, start=0):
    for i in range(start, len(lines)):
        if re.search(pat, lines[i]):
            return i
    return -1


i_open = idx(r'open(at)?\(.*config\.tmp.*O_WRONLY')
i_write = idx(r'write\(\d+, "new contents"', i_open)
i_fs1 = idx(r"fsync\(", i_write)
i_ren = idx(r'rename\(.*config\.tmp.*config"', i_fs1)
i_dir = idx(r'open(at)?\(.*O_DIRECTORY', i_ren)
i_fs2 = idx(r"fsync\(", i_dir)
check(0 <= i_open < i_write < i_fs1 < i_ren < i_dir < i_fs2, "ex4: open tmp, write, fsync, rename, open directory, fsync (in that order)", (i_open, i_write, i_fs1, i_ren, i_dir, i_fs2))
check(open(target).read() == "new contents" and not os.path.exists(target + ".tmp"), "ex4: the target holds the new contents and the temporary name is gone")

# ex5: equal-jitter bounds
p = sh(build("ex5_backoff"))
rows = p.stdout.strip().split("\n")
ceil = [int(re.search(r"ceiling (\d+)", r).group(1)) for r in rows]
check(ceil == [50, 100, 200, 400, 400, 400, 400] and all(r.endswith("true") for r in rows), "ex5: ceilings 50,100,200,400,400,400,400 ms and every draw within [ceiling/2, ceiling]", p.stdout)

# ex6: no leak, only OutOfMemory, at every allocation; and the control that leaks
p = sh(f"zig test --dep lib -Mroot={HERE}/ex6_oom_test.zig -Mlib={LIB} --cache-dir {work}/cache")
check(p.returncode == 0, "ex6: open + put + del pass checkAllAllocationFailures", p.stdout + p.stderr)
src = open(f"{HERE}/ex6_oom_test.zig").read().replace("    defer s.deinit();\n    try s.put(\"new\"", "    try s.put(\"new\"")
open(f"{work}/ex6_leaky.zig", "w").write(src)
p = sh(f"zig test --dep lib -Mroot={work}/ex6_leaky.zig -Mlib={LIB} --cache-dir {work}/cache")
check(p.returncode != 0 and "leak" in (p.stdout + p.stderr).lower(), "ex6 control: forgetting s.deinit() is caught as a leak", (p.stdout + p.stderr)[-400:])

# challenge: compaction survives a power cut at every step
exe = build("challenge_compact")


def kv(*a):
    return subprocess.run([KVLOG] + list(a), capture_output=True, text=True, timeout=60)


def fresh_db(name):
    path = os.path.join(work, name)
    for i in range(30):
        kv("put", path, "k%d" % (i % 4), "value-%d" % i)
    kv("del", path, "k3")
    return path


for stop in ["mid-write", "before-rename", "after-rename", ""]:
    path = fresh_db("db-" + (stop or "full"))
    before = kv("dump", path).stdout
    size_before = os.path.getsize(path)
    env = dict(os.environ, COMPACT_STOP=stop)
    p = subprocess.run([exe, path], env=env, capture_output=True, text=True, timeout=60)
    ok_rc = (p.returncode == 99) if stop else (p.returncode == 0)
    after = kv("dump", path).stdout
    check(ok_rc and after == before and before != "", f"challenge: compaction {'stopped at ' + stop if stop else 'completed'}: same data afterwards", (p.returncode, before, after, p.stderr))
    if stop == "":
        check(os.path.getsize(path) < size_before and not os.path.exists(path + ".new"), "challenge: the log got smaller and no .new file is left", (size_before, os.path.getsize(path)))
    if stop in ("mid-write", "before-rename"):
        p2 = subprocess.run([exe, path], capture_output=True, text=True, timeout=60)  # the next run cleans up the leftover
        check(p2.returncode == 0 and kv("dump", path).stdout == before and not os.path.exists(path + ".new"), f"challenge: after a crash at {stop}, the next compaction cleans up the leftover .new file")

# documentation exercise
check(sh("getconf PIPE_BUF /").stdout.strip() == "4096", "doc: PIPE_BUF is 4096")
p = sh(os.path.join(CH, "zig-out", "bin", "shortio"))
check("write of 4096 into 100 free bytes: error.WouldBlock (all or nothing)" in p.stdout and "write of 5000 returned 4096" in p.stdout, "doc: atomic up to PIPE_BUF, cut short beyond it (shortio)", p.stdout)
man = sh("man 7 pipe 2>/dev/null | col -b")
if "PIPE_BUF" in man.stdout:
    check("PIPE_BUF" in man.stdout and "65,536" in man.stdout, "doc: man 7 pipe mentions PIPE_BUF and the 65,536-byte capacity")
else:
    print("skip  doc: man 7 pipe is not installed")

shutil.rmtree(work, ignore_errors=True)
print("pass" if not failed else f"{failed} FAILED")
sys.exit(1 if failed else 0)
