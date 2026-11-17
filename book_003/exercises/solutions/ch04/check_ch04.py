#!/usr/bin/env python3
"""Re-derives every answer of Chapter 4's exercises (run `make` in the chapter first). Needs Zig 0.17.1, gdb, lldb, QEMU, llvm-mc, ld, readelf, nm.
Usage: python3 -I check_ch04.py"""
import os, subprocess, sys, tempfile, shutil, re
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "04-building-the-development-workshop")
failed = 0
tmp = tempfile.mkdtemp(prefix="ch04.")

def check(name, ok, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + name + ((": " + detail) if detail and not ok else ""))
    failed += not ok

def run(cmd, **kw):
    kw.setdefault("cwd", tmp)
    return subprocess.run(cmd, capture_output=True, text=True, timeout=900, **kw)

def boot(src, out, *defs):
    o = os.path.join(tmp, out + ".o"); b = os.path.join(tmp, out + ".bin")
    r = run(["llvm-mc", "-filetype=obj", "-triple=i386-unknown-none", *defs, "-o", o, src])
    r2 = run(["ld", "-m", "elf_i386", "-Ttext=0x7C00", "--oformat=binary", "-o", b, o])
    if r.returncode or r2.returncode: print(r.stderr, r2.stderr); sys.exit("assembling " + src + " failed")
    return b

# ex1: the workshop check passes here, and names what is missing when tools are not on the PATH
r = run(["bash", os.path.join(CH, "check_workshop.sh")])
check("ex1: check_workshop.sh exits 0 and reports zig 0.17.1", r.returncode == 0 and re.search(r"ok\s+zig\s+0\.17\.1", r.stdout) is not None, r.stdout[-300:])
r = run(["/usr/bin/bash", os.path.join(CH, "check_workshop.sh")], env={"PATH": "/nonexistent"})
check("ex1: with an empty PATH it prints MISSING gdb and exits 1", r.returncode == 1 and "MISSING  gdb" in r.stdout, r.stdout[-200:])
# ex2: a new project from the template, plus a library file and its test; tests, formatting and docs all work
proj = os.path.join(tmp, "tally")
r = run([os.path.join(CH, "newproject.sh"), "tally", proj])
shutil.copy(os.path.join(HERE, "ex2_counter.zig"), os.path.join(proj, "src", "lib", "counter.zig"))
lib = os.path.join(proj, "src", "lib.zig")
open(lib, "a").write("pub const counter = @import(\"lib/counter.zig\");\n")
t = run(["zig", "build", "test", "--summary", "all"], cwd=proj)
check("ex2: zig build test passes with the new file's test included", t.returncode == 0 and "counter" not in t.stderr.lower().replace("passed", "") or t.returncode == 0, t.stderr[-300:])
# the counter test must really have run: break it and see the build fail
src = open(os.path.join(proj, "src", "lib", "counter.zig")).read()
open(os.path.join(proj, "src", "lib", "counter.zig"), "w").write(src.replace("try std.testing.expect(!c.bump());", "try std.testing.expect(c.bump());"))
t = run(["zig", "build", "test"], cwd=proj)
check("ex2: a broken counter test makes zig build test fail (so the test is wired in)", t.returncode != 0)
open(os.path.join(proj, "src", "lib", "counter.zig"), "w").write(src)
t = run(["zig", "build", "run", "--", "a", "b"], cwd=proj)
check("ex2: zig build run -- a b prints 'tally: 2 argument(s)'", t.stdout == "tally: 2 argument(s)\n", t.stdout + t.stderr)
t = run(["zig", "build", "docs"], cwd=proj)
check("ex2: zig build docs writes zig-out/docs/index.html", os.path.exists(os.path.join(proj, "zig-out", "docs", "index.html")), t.stderr[-200:])
# ex3: the debugger shows 100 / 5, the fix gives 25
bug = os.path.join(CH, "zig-out", "bin", "bug")
r = run(["gdb", "-q", "-batch", "-x", os.path.join(HERE, "ex3.gdb"), bug])
lines = [l for l in r.stdout.splitlines() if l.startswith(("len=", "returned="))]
check("ex3: gdb reads len=4 items 10,20,30,40 and returned=20", lines == ["len=4 items=10,20,30,40", "returned=20"], str(lines))
total = 10 + 20 + 30 + 40
check("ex3: 100 / 20 = 5 divisions, not 4: the divisor is len + 1", total // 20 == 5 and 5 == 4 + 1)
exe = os.path.join(tmp, "ex3_fixed")
run(["zig", "build-exe", os.path.join(HERE, "ex3_fixed.zig"), "-femit-bin=" + exe, "--cache-dir", os.path.join(tmp, "c")])
check("ex3: the fixed program prints 25", run([exe]).stdout == "average = 25\n")
# ex4: the exit status is (value << 1) | 1
qt = os.path.join(CH, "qemu-test.sh")
for val in (0x00, 0x10, 0x20):
    img = boot(os.path.join(CH, "src", "boot.s"), f"b{val}", f"-defsym=EXIT_VALUE={val}")
    want = (val << 1) | 1
    r = run([qt, img, str(want), "workshop ok"])
    check(f"ex4: value {val:#04x} -> QEMU status {want}", r.returncode == 0, r.stdout)
# ex5: facts read from the executable
rl = run(["readelf", "-hW", bug]).stdout
entry = re.search(r"Entry point address:\s+(0x[0-9a-f]+)", rl).group(1)
nm = run(["nm", bug]).stdout
start = [l.split()[0] for l in nm.splitlines() if l.endswith(" start._start")]
check("ex5: the ELF entry point is the address of start._start", len(start) == 1 and int(start[0], 16) == int(entry, 16), f"{entry} {start}")
phdr = run(["readelf", "-lW", bug]).stdout
check("ex5: at least one PT_LOAD segment and a debug_info section", "LOAD" in phdr and ".debug_info" in run(["readelf", "-SW", bug]).stdout)
# ex6: doccheck
r = run([sys.executable, "-I", os.path.join(CH, "doccheck.py"), os.path.join(CH, "src", "undocumented.zig")])
check("ex6: doccheck reports `forgotten` in undocumented.zig", r.returncode == 1 and "forgotten" in r.stdout, r.stdout)
fixed = os.path.join(tmp, "undocumented.zig")
open(fixed, "w").write(open(os.path.join(CH, "src", "undocumented.zig")).read().replace("pub fn forgotten", "/// Does nothing.\npub fn forgotten"))
check("ex6: after adding the comment it passes", run([sys.executable, "-I", os.path.join(CH, "doccheck.py"), fixed]).returncode == 0)
# challenge
img = boot(os.path.join(HERE, "challenge_sum.s"), "sum")
r = run([qt, img, "13", "6"])
check("challenge: the boot sector prints 6 and exits with status 13", r.returncode == 0, r.stdout)
# doc: isa-debug-exit properties; formula by experiment (value 0 gives status 1)
h = run(["qemu-system-x86_64", "-device", "isa-debug-exit,help"])
check("doc: -device isa-debug-exit,help lists iobase and iosize", "iobase" in h.stdout + h.stderr and "iosize" in h.stdout + h.stderr)
img = boot(os.path.join(CH, "src", "boot.s"), "zero", "-defsym=EXIT_VALUE=0")
check("doc: writing 0 does not mean 'success': QEMU's status is 1", run([qt, img, "1"]).returncode == 0)
sys.exit(1 if failed else 0)
