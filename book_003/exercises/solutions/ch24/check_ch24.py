#!/usr/bin/env python3
"""check_ch24.py - re-derive the Chapter 24 solutions (run `make` in book_003/chapters/24-runtimes first)."""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "24-runtimes"))
os.chdir(CH)
bad = 0
TMP = tempfile.mkdtemp(prefix="ch24-")
FREELIST = os.path.normpath(os.path.join(CH, "..", "07-memory-allocators", "src", "freelist.zig"))


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, inp=None, env=None):
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=600, input=inp, env=env)
    return r.returncode, r.stdout + r.stderr


def sol(name):
    return os.path.join(HERE, name)


def build_rt(src, out):
    """Build a program for our own runtime from outside build.zig: the same flags as the chapter's build."""
    common = ["-O", "ReleaseSafe", "-target", "x86_64-linux-none"]
    cmd = ["zig", "build-exe", "--image-base", "0x400000", "-fno-PIE", f"-femit-bin={out}",
           *common, "--dep", "rt", "--dep", "green", f"-Mroot={src}",
           *common, "--dep", "freelist", f"-Mrt={CH}/src/rt.zig",
           *common, f"-Mgreen={CH}/src/green.zig",
           *common, f"-Mfreelist={FREELIST}"]
    rc, o = run(*cmd)
    if rc != 0:
        print(o)
    return rc == 0


# ex1: what does each program depend on?
rc, deps = run("./rtdeps.sh", *(f"out/cmp/{n}" for n in ("hello_c", "hello_c_static", "hello_zig", "hello_zig_libc", "hello_rt")))
rows = {l.split()[0]: l.split() for l in deps.splitlines()[1:]}
check("libc.so.6" in rows["hello_c"] and rows["hello_c"][2] != "-", "ex1: hello_c has an interpreter and needs libc.so.6")
check(all(rows[n][2] == "-" and rows[n][3] == "-" and rows[n][4] == "0" for n in ("hello_c_static", "hello_zig", "hello_rt")), "ex1: the static C program, the Zig program and hello_rt have no interpreter, no needed library, no imports")
check("libc.so.6" in rows["hello_zig_libc"], "ex1: the same Zig program linked with the C library needs libc.so.6 again")
_, names_c = run("../01-what-is-systems-programming/trace.sh", "names", "out/cmp/hello_c")
_, names_s = run("../01-what-is-systems-programming/trace.sh", "names", "out/cmp/hello_c_static")
_, names_r = run("../01-what-is-systems-programming/trace.sh", "names", "out/cmp/hello_rt")
check("openat" in names_c.split() and "openat" not in names_s.split(), "ex1: only the dynamic C program opens files before main (it loads libc.so.6)")
check(names_r.split() == ["execve", "write", "exit_group"], "ex1: hello_rt makes exactly three system calls: execve, write, exit_group")

# ex2: reverse echo
exe = f"{TMP}/revecho"
check(build_rt(sol("ex2-revecho.zig"), exe), "ex2: revecho builds on our runtime")
rc, out = run(exe, "one", "two", "three")
check(rc == 4 and out == "three\ntwo\none\n", "ex2: revecho prints the arguments in reverse and exits with argc")

# ex3: thread-local storage without the runtime's set-up
_, g = run("gdb", "-batch", "-ex", "run", "-ex", "x/i $pc", "-ex", "p/x $fs_base", "zig-out/bin/rt_tls_off")
check("%fs:" in g and "SIGSEGV" in g and "$1 = 0x0" in g, "ex3: rt_tls_off dies with SIGSEGV on an instruction that addresses %fs: with fs_base = 0")
_, g = run("gdb", "-batch", "-ex", "break rt.exit", "-ex", "run", "-ex", "p/x $fs_base", "zig-out/bin/rt_tls")
check(re.search(r"\$1 = 0x[0-9a-f]*[1-9a-f][0-9a-f]*", g) is not None, "ex3: with the runtime's TLS set-up fs_base is not zero")

# ex4: exit handlers
exe = f"{TMP}/exit"
check(build_rt(sol("ex4-exit.zig"), exe), "ex4: the exit-handler program builds")
rc, out = run(exe)
check(rc == 0 and out == "main is done\nhandler 3\nhandler 2\nhandler 1\n", "ex4: handlers run last-in first-out, after main, and before the buffer is flushed (main's line comes first because it was written first)")
rc, out = run("zig-out/bin/rt_panic", "explicit")
check(rc == 101 and "exit handler ran" not in out and out.strip() == "runtime panic: the program gave up", "ex4: a panic skips the exit handlers and exits with 101")
rc, out = run("zig-out/bin/rt_panic", "exit")
check(rc == 42 and out == "starting\nexit handler ran\n", "ex4: rt.exit(42) runs them")

# ex5: green threads with unequal work, against a model of the round robin
exe = f"{TMP}/green"
check(build_rt(sol("ex5-green.zig"), exe), "ex5: the green-thread program builds")
rc, out = run(exe)


def model():
    steps = {1: 1, 2: 3, 3: 2}
    state = {0: "ready", **{i: "ready" for i in steps}}
    prog = {i: 1 for i in steps}                 # the next step each worker will print
    lines = []
    cur = 0

    def yield_():
        nonlocal cur
        nxt = cur
        for _ in range(8):
            nxt = (nxt + 1) % 8
            if state.get(nxt) == "ready":
                break
        else:
            return
        cur = nxt

    # drive: thread 0 loops "yield while any worker is ready"; a worker prints, yields, and when done becomes done and yields
    pc = {i: "start" for i in steps}
    guard = 0
    while guard < 1000:
        guard += 1
        if cur == 0:
            if not any(state[i] == "ready" for i in steps):
                break
            yield_()
        else:
            i = cur
            if prog[i] <= steps[i]:
                lines.append(f"T{i} {prog[i]}/{steps[i]}")
                prog[i] += 1
                yield_()
            else:
                state[i] = "done"
                yield_()
    return "".join(l + "\n" for l in lines)


check(rc == 0 and out == model(), "ex5: the output equals a model of round-robin scheduling: " + out.replace("\n", " | "))

# ex6: reverse a list on the collector, with a tiny threshold, on both runtimes
for exe_name in ("mu", "mu_rt"):
    rc, out = run(f"zig-out/bin/{exe_name}", "--gc-threshold", "3", "--keep-dead", "--stats", sol("ex6-reverse.mu"))
    lines = out.splitlines()
    m = re.match(r"collections (\d+), allocated (\d+), freed (\d+), peak live (\d+)", lines[-1])
    check(rc == 0 and lines[:-1] == ["5", "4", "3", "2", "1"] and m and int(m.group(1)) > 0 and int(m.group(2)) == 10, f"ex6: {exe_name} prints 5..1, allocates 10 pairs and collects ({lines[-1]})")
_, ref = run("python3", "mu_ref.py", sol("ex6-reverse.mu"))
check(ref == "5\n4\n3\n2\n1\n", "ex6: the reference interpreter agrees")

# challenge: the `len` opcode
c = f"{TMP}/vm.zig"
shutil.copy("src/vm.zig", c)
rc, out = run("patch", "-s", c, sol("challenge-len.patch"))
check(rc == 0, "challenge: the patch applies to src/vm.zig")
rc, out = run("zig", "test", c)
check(rc == 0 and "All 8 tests passed" in out, "challenge: with `len` the machine's 8 tests pass (one is new)")

# documentation exercise: the initial process state
_, g = run("gdb", "-batch", "-ex", "break _start", "-ex", "run", "-ex", "p/x (long)$rsp & 15", "-ex", "p *(long *)$rsp", "-ex", "p/x $rdx", "-ex", "x/s *(char **)($rsp + 8)",
           "--args", "zig-out/bin/hello_rt", "a", "b")
vals = re.findall(r"\$\d+ = (\S+)", g)
check(vals[:3] == ["0x0", "3", "0x0"], "doc: at _start rsp is 16-byte aligned, *rsp = argc = 3 and rdx = 0 (no function to register with atexit)")
check("hello_rt" in g, "doc: argv[0] is the first string above the argument count")
for f in ("ex1-answer.md", "ex3-answer.md", "challenge-notes.md", "doc-answers.md"):
    check(os.path.exists(sol(f)), "exists: " + f)

shutil.rmtree(TMP, ignore_errors=True)
print("FAILED" if bad else "all pass")
sys.exit(1 if bad else 0)
