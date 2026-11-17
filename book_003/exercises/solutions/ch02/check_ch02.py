#!/usr/bin/env python3
"""Re-derives every answer of Chapter 2's exercises (run `make` in the chapter first). Needs Zig 0.17.1.
Usage: python3 -I check_ch02.py"""
import os, subprocess, sys, tempfile, gzip, time
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "02-understanding-the-operating-system-interface")
BIN = os.path.join(CH, "zig-out", "bin")
SYS = os.path.join(CH, "src", "sys.zig")
failed = 0
tmp = tempfile.mkdtemp(prefix="ch02.")

def check(name, ok, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + name + ((": " + detail) if detail and not ok else ""))
    failed += not ok

def run(cmd, **kw):
    kw.setdefault("cwd", tmp)
    return subprocess.run(cmd, capture_output=True, text=True, timeout=300, **kw)

def build(src):
    exe = os.path.join(tmp, os.path.splitext(src)[0])
    r = run(["zig", "build-exe", "--dep", "sys", "-Mroot=" + os.path.join(HERE, src), "-Msys=" + SYS, "-femit-bin=" + exe, "--cache-dir", os.path.join(tmp, "c")])
    if r.returncode: print(r.stderr); sys.exit("build failed: " + src)
    return exe

root = os.geteuid() == 0
# ex1
want = run([sys.executable, "-I", os.path.join(HERE, "ex1_tbl.py")]).stdout.strip()
got = run([BIN + "/sysnum"]).stdout.splitlines()[0]
check("ex1: syscall_64.tbl and std.os.linux.SYS agree (" + want + ")", want == got, got)
# ex2
r = run([build("ex2_pipe.zig")])
check("ex2: the child's answer reaches the parent through a pipe", r.stdout == "parent received: 42\n", r.stdout + r.stderr)
# ex3
r = run([build("ex3_mprotect.zig")])
check("ex3: mprotect read-only kills a writer, read-write allows it, the parent's copy is untouched",
      r.stdout == "read-write: write allowed\nread-only : write killed the child (SEGV)\nthe parent can still read it: 7\nread-write again: write allowed\n", r.stdout + r.stderr)
# ex4
r = run([build("ex4_dirperm.zig")])
exp = "dir   open perm-dir/file.txt\n0700  allowed\n0600  Acces\n0400  Acces\n0100  allowed\n0000  Acces\n"
check("ex4: opening a file needs execute (search) permission on its directory, not read", root or r.stdout == exp, r.stdout + r.stderr)
# ex5
exe = build("ex5_envget.zig")
std_get = lambda env, *names: run([BIN + "/envdump", "get", *names], env=env).stdout
env = {"A": "1", "B": "2", "AB": "3"}
check("ex5: B=2", run([exe, "B"], env=env).stdout == "B=2\n")
check("ex5: C is unset", run([exe, "C"], env=env).stdout == "C (unset)\n")
check("ex5: name A is not a prefix match for AB", run([exe, "A"], env={"AB": "3"}).stdout == "A (unset)\n")
check("ex5: agrees with the standard library's environment map", run([exe, "B"], env=env).stdout == std_get(env, "B"))
check("ex5: empty environment", run([exe, "B"], env={}).stdout == "B (unset)\n")
# challenge
exe = build("challenge_procfds.zig")
p = subprocess.Popen(["sh", "-c", "exec sleep 30 3</dev/null 4</dev/null"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
time.sleep(0.5)
r = run([exe, str(p.pid)])
p.kill(); p.wait()
check("challenge: sleep with descriptors 0-4 open", r.stdout == "sleep: 5 open descriptors\n", r.stdout + r.stderr)
# doc
man = gzip.open("/usr/share/man/man7/pipe.7.gz", "rt").read()
check("doc: pipe(7) says 16 pages, 65,536 bytes", "16 pages" in man and "65,536 bytes" in man)
r = run([build("doc_pipecap.zig")])
check("doc: the kernel agrees: 65536 reported, 65536 accepted", r.stdout == "F_GETPIPE_SZ = 65536; bytes accepted before Again: 65536\n", r.stdout + r.stderr)
sys.exit(1 if failed else 0)
