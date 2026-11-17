#!/usr/bin/env python3
"""check_ch05.py - build and run the Chapter 5 solutions and compare with the expected output (run `make` in the chapter first)."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "05-processes-and-threads")
LIB = os.path.join(CH, "src", "lib.zig")
failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:600])


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=600, **kw)


subprocess.run(["zig", "build"], cwd=CH, check=True, capture_output=True)
work = tempfile.mkdtemp(prefix="ch05-")


def build(name, uses_lib=False):
    exe = os.path.join(work, name)
    mods = f"--dep lib -Mroot={HERE}/{name}.zig -Mlib={LIB}" if uses_lib else f"-Mroot={HERE}/{name}.zig"
    p = sh(f"zig build-exe -O Debug {mods} -femit-bin={exe} --cache-dir {work}/cache", cwd=work)
    if p.returncode != 0:
        check(False, f"{name} builds", p.stderr)
    return exe


launch = os.path.join(CH, "zig-out", "bin", "launch")

# ex1: shell flattens "killed by 9" into 137
a = sh(f"{launch} sh -c 'kill -9 $$'").stdout
b = sh(f"""{launch} sh -c 'sh -c "kill -9 \\$\\$"; echo $?'""").stdout
check(a == "killed by signal 9\n" and b == "| Killed\n| 137\nexited with status 0\n", "ex1: launch says signal 9; the shell says 137 = 128 + 9", (a, b))
check(os.path.exists(os.path.join(HERE, "ex1-answer.md")), "ex1: answer file present")

# ex2: zombie
p = sh(build("ex2_zombie"))
check(p.stdout == "child state before wait: Z\nafter wait4, /proc/{pid}/stat: NOENT\n", "ex2: the unreaped child is Z; after wait4 its /proc entry is gone", p.stdout + p.stderr)

# ex3: pipeline
p = sh(build("ex3_pipeline"))
check(p.stdout == "HELLO\n", "ex3: echo hello | tr a-z A-Z prints HELLO", p.stdout + p.stderr)

# ex4: SIGCHLD reaping loop
p = sh(build("ex4_sigchld"))
check(p.stdout == "reaped 3 children; handler invocations <= 3: true\n", "ex4: three children reaped by a loop in the handler", p.stdout + p.stderr)

# ex5: primes with the pool
p = sh(build("ex5_primes", True))
check(p.stdout == "primes below 100000: 9592\n", "ex5: 9592 primes below 100000 (pi(10^5))", p.stdout + p.stderr)

# ex6: deadlock
p = sh(build("ex6_deadlock", True))
check(p.stdout == "thread 1: state S, in system call 202 (202 is futex)\nthread 2: state S, in system call 202 (202 is futex)\n",
      "ex6: both threads are asleep in the futex system call (202)", p.stdout + p.stderr)

# challenge: restart supervisor
counter = os.path.join(work, "counter")
exe = build("challenge_restart", True)
p = sh(f"{exe} {counter}")
check(p.stdout == "run 1: attempt 1; exit 1\nrun 2: attempt 2; exit 1\nrun 3: attempt 3; exit 0\nsucceeded after 3 run(s)\n", "challenge: fails twice, succeeds on the third run", p.stdout + p.stderr)

# documentation exercise
p = sh(build("doc_fork_pending"))
check(p.stdout == "child:  pending=false blocked=true\nparent: pending=true blocked=true\n",
      "doc: fork(2): the child's pending set is empty, its blocked mask is a copy", p.stdout + p.stderr)

sys.exit(1 if failed else 0)
