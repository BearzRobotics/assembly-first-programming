#!/usr/bin/env python3
"""check_ch21.py: build and run the Chapter 21 exercise solutions and compare with the verified results."""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
failures = []


def check(ok, what, detail=""):
    if not ok:
        failures.append(what)
        print(f"FAIL: {what} {detail}")


def sh(cmd, **kw):
    kw.setdefault("capture_output", True)
    kw.setdefault("timeout", 60)
    return subprocess.run(cmd, **kw)


tmp = tempfile.mkdtemp()


def build_asm(name):
    obj = os.path.join(tmp, name + ".o")
    exe = os.path.join(tmp, name)
    p = sh(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-g", "-o", obj, os.path.join(HERE, name + ".asm")])
    check(p.returncode == 0, f"assemble {name}", p.stderr.decode())
    p = sh(["clang", "-o", exe, obj])
    check(p.returncode == 0, f"link {name}", p.stderr.decode())
    return exe


exe = build_asm("ex2-args-reverse")
p = sh([exe, "a", "b", "c"])
check(p.stdout.decode() == "c\nb\na\n" + exe + "\n", "ex2 prints the arguments in reverse", p.stdout.decode())

exe = build_asm("ex3-rand")
ref = os.path.join(tmp, "ex3-ref")
sh(["gcc", "-o", ref, os.path.join(HERE, "ex3-rand-reference.c")], check=True)
a, b = sh([exe]).stdout, sh([ref]).stdout
check(a == b == b"1 1 6 4 5 \n", "ex3: assembly and C give the same five rolls", f"{a!r} {b!r}")

exe = build_asm("ex4-strftime-date")
check(sh([exe]).stdout == b"1970-01-01\n", "ex4 prints 1970-01-01")

exe = build_asm("ex5-align-probe")
check(sh([exe]).stdout.decode() == "0 pushes: rsp mod 16 = 8\n1 pushes: rsp mod 16 = 0\n2 pushes: rsp mod 16 = 8\n3 pushes: rsp mod 16 = 0\n",
      "ex5 alignment probe")

obj = os.path.join(tmp, "max3.o")
sh(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-g", "-o", obj, os.path.join(HERE, "ex6-max3.asm")], check=True)
exe = os.path.join(tmp, "ex6")
sh(["clang", "-Wall", "-o", exe, os.path.join(HERE, "ex6-max3.c"), obj], check=True)
p = sh([exe])
check(p.stdout == b"max3 agrees with C on 100000 random triples\n", "ex6 max3 against C", p.stdout.decode())

exe = build_asm("challenge-sortnames")
check(sh([exe]).stdout.decode() == "Ann: 9\nBo: 12\nMira: 14\nZoe: 17\n", "challenge: records sorted by name")

# ex7: the Windows exit-length variant (needs llvm-mc, llvm-dlltool, ld or lld-link; Wine to run it)
if shutil.which("llvm-dlltool"):
    wsrc = os.path.abspath(os.path.join(HERE, "..", "..", "..", "chapters", "20-c-ffi", "windows"))
    wdir = os.path.join(tmp, "win")
    os.mkdir(wdir)
    shutil.copy(os.path.join(HERE, "ex7-greet-exit-length.asm"), os.path.join(wdir, "greet.asm"))
    shutil.copy(os.path.join(wsrc, "kernel32.def"), wdir)
    shutil.copy(os.path.join(wsrc, "Makefile"), wdir)
    p = sh(["make", "-s", "greet.exe"], cwd=wdir)
    check(p.returncode == 0, "build ex7", p.stdout.decode() + p.stderr.decode())
    if shutil.which("wine") and p.returncode == 0:
        env = dict(os.environ, WINEDEBUG="-all")
        for given, code in ((b"Zoe\n", 3), (b"Mira\r\n", 4), (b"", 0)):
            q = sh(["wine", os.path.join(wdir, "greet.exe")], input=given, env=env)
            check(q.returncode == code, f"ex7 exit status for {given!r}", f"{q.returncode}")
else:
    print("note: llvm-dlltool not found; ex7 skipped")

shutil.rmtree(tmp)
if failures:
    print(f"{len(failures)} failure(s)")
    sys.exit(1)
print("all Chapter 21 solution checks passed")
