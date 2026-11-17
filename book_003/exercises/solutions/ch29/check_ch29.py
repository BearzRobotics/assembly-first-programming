#!/usr/bin/env python3
"""check_ch29.py - re-runs every solution of Chapter 29 and compares with the stated results.
    python3 -I check_ch29.py          (needs the chapter built: make -C book_003/chapters/29-debugging-systems-software)"""
import os
import re
import signal
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "29-debugging-systems-software"))
fails = 0


def run(cmd, timeout=600, **kw):
    p = subprocess.run(cmd, cwd=CH, capture_output=True, text=True, timeout=timeout, shell=isinstance(cmd, str), **kw)
    return p.returncode, p.stdout + p.stderr


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "\n      " + detail[-600:]))
    fails += not ok


def src_line(n):
    return open(os.path.join(CH, "src", "fault.zig"), encoding="utf-8").read().split("\n")[n - 1].strip()


def line_of(text):
    for i, l in enumerate(open(os.path.join(CH, "src", "fault.zig"), encoding="utf-8").read().split("\n"), 1):
        if text in l:
            return i
    raise KeyError(text)


# ex1 -- read a panic
rc, out = run("./run_fault.sh debug overflow")
n = line_of("return x + 1;")
check("ex1: the first frame of the overflow is src/fault.zig:%d in add_one (the `return x + 1;` line)" % n,
      f"fault.zig:{n}:14 in add_one" in out and "panic: integer overflow" in out and "killed by signal ABRT (6)" in out and src_line(n) == "return x + 1;", out)
check("ex1: the call is on the line of the `.overflow =>` case", f"fault.zig:{line_of('.overflow =>')}:62 in main" in out, out)

# ex2 -- one bug, three builds
rc, out = run("./variants.sh")
rows = {l.split()[0]: re.split(r"\s{2,}", l.strip())[1:] for l in out.splitlines()[1:]}
check("ex2: divzero: Debug and ReleaseSafe abort (ABRT), ReleaseFast gets the CPU's SIGFPE",
      rows.get("divzero") == ["signal ABRT", "signal ABRT", "signal FPE"], out)
check("ex2: unwrap and index end normally (exit 0) in ReleaseFast", rows.get("unwrap", [""] * 3)[2] == "exit 0" and rows.get("index", [""] * 3)[2] == "exit 0", out)
check("ex2: the segmentation fault of Debug and ReleaseSafe is turned into an abort, ReleaseFast ends with SEGV",
      rows.get("segv") == ["signal ABRT", "signal ABRT", "signal SEGV"], out)

# ex3 -- core dump of a sleeping program
rc, out = run("./core.sh")
check("ex3: a core of the sleeping program shows main inside read", "core file written: yes" in out and "#1 os.linux.read" in out and "#2 stall.main" in out, out)

# ex4 -- the leak report
rc, out = run("./run_fault.sh debug leak")
n = line_of("_ = try a.alloc(u8, 100);")
check("ex4: the leak report names the allocation (src/fault.zig:%d) and deinit says leak" % n,
      "error(DebugAllocator): memory address ADDR leaked:" in out and f"fault.zig:{n}:28 in main" in out and "deinit says leak" in out, out)

# ex5 -- git bisect with the bug in another place
with tempfile.TemporaryDirectory(prefix="bis") as d:
    rc, out = run(f"BUG_AT=5 ./bisect_demo.sh {d}/a")
    check("ex5: with the bug in commit 5 the bisect names it after 4 tests", "first bad commit: step 05: write the README" in out and "tested by the bisect: 4" in out, out)
    rc, out = run(f"BUG_AT=12 ./bisect_demo.sh {d}/b")
    check("ex5: with only the newest commit bad the bisect needs 3 tests", "first bad commit: step 12: bump the version" in out and "tested by the bisect: 3" in out, out)
    rc, out = run(f"./bisect_demo.sh {d}/c")
    check("ex5: the default bug (commit 8) is found after 4 tests", "first bad commit: step 08: speed up the loop" in out and "tested by the bisect: 4" in out, out)

# ex6 -- delta debugging
rc, out = run("python3 -I ddmin.py big_input.txt")
check("ex6: ddmin shrinks 258 bytes to the 2 bytes %7 in 12 test runs", "original: 258 bytes" in out and "minimal: 2 bytes: b'%7'" in out and "test runs: 12" in out, out)

# challenge -- the program that never finishes
rc, out = run("timeout 3 ./zig-out/bin/hang")
check("challenge: hang is still running after 3 seconds (killed by timeout, status 124)", rc == 124, out)
rc, out = run("./hang_diag.sh")
check("challenge: two threads asleep, in futex waits (FUTEX_WAIT 1 for join, FUTEX_WAIT_PRIVATE 0 for the worker)",
      "state of each: S S" in out and "FUTEX_WAIT, 1" in out and "FUTEX_WAIT_PRIVATE, 0" in out, out)
check("challenge: the worker has seen 3 jobs with a sum of 60", "#2 hang.worker" in out and "$1 = 3" in out and "$2 = 60" in out and "Thread.join" in out, out)
with tempfile.TemporaryDirectory(prefix="fix") as d:
    rc, out = run(["zig", "build-exe", os.path.join(HERE, "challenge-fixed.zig"), f"-femit-bin={d}/fixed", "--cache-dir", os.path.join(CH, ".zig-cache")], timeout=900)
    check("challenge: the fixed program compiles", rc == 0, out)
    rc, out = run([f"{d}/fixed"], timeout=20)
    check("challenge: the fixed program finishes with the sum of the three jobs", rc == 0 and "worker summed 60" in out and "hang: finished" in out, out)

# documentation exercise -- default actions of signals and the exit statuses a shell reports
man = subprocess.run("man 7 signal 2>/dev/null | col -b", shell=True, capture_output=True, text=True).stdout
if "SIGSEGV" in man:
    row = lambda n: [re.split(r"\s+", l.strip())[2:3] for l in man.splitlines() if re.match(rf"\s*{n}\s+\S+\s+(Core|Term|Ign|Stop|Cont)\s", l)]
    check("doc: signal(7) says SIGSEGV and SIGABRT are Core and SIGTERM is Term", row("SIGSEGV") == [["Core"]] and row("SIGABRT") == [["Core"]] and row("SIGTERM") == [["Term"]], f"{row('SIGSEGV')} {row('SIGABRT')} {row('SIGTERM')}")
else:
    print("skip  doc: man 7 signal is not installed (apt install manpages)")
def statuses(binary):
    got = {}
    for name, sig in (("SEGV", signal.SIGSEGV), ("ABRT", signal.SIGABRT), ("TERM", signal.SIGTERM)):
        p = subprocess.Popen([os.path.join(CH, binary), "spin"], stderr=subprocess.DEVNULL,
                             preexec_fn=lambda: __import__("resource").setrlimit(__import__("resource").RLIMIT_CORE, (0, 0)))
        time.sleep(0.5)
        p.send_signal(sig)
        st = p.wait()
        got[name] = 128 - st if st < 0 else st
    return got


check("doc: ReleaseFast stall: SEGV, ABRT and TERM end a process with statuses 139, 134, 143 (128 + signal number)",
      statuses("out/fast/bin/stall") == {"SEGV": 139, "ABRT": 134, "TERM": 143}, str(statuses("out/fast/bin/stall")))
check("doc: Debug stall: SEGV sent from outside also ends with 134, because Zig's handler runs and aborts; ABRT and TERM as predicted",
      statuses("zig-out/bin/stall") == {"SEGV": 134, "ABRT": 134, "TERM": 143}, str(statuses("zig-out/bin/stall")))
rc, out = run("./run_fault.sh safe segv")
rc2, out2 = run("./run_fault.sh fast segv")
check("doc: but Zig's own SIGSEGV handler turns the segfault of a safe build into an abort (134); ReleaseFast gets the raw 139",
      "killed by signal ABRT (6)" in out and "killed by signal SEGV (11)" in out2, out + out2)

# section 29 labs the chapter pins
rc, out = run("./symbolize.sh")
check("29.3: llvm-symbolizer turns the trace address of `at` into fault.at, fault.zig:%d:17" % line_of("return items[i];"), out.split() == ["fault.at", f"fault.zig:{line_of('return items[i];')}:17"], out)
rc, out = run("./tsan.sh")
check("29.8: ThreadSanitizer reports the data race on tsan_race.counter and the process ends with status 66",
      "WARNING: ThreadSanitizer: data race" in out and "Location is global 'tsan_race.counter'" in out and "exit status 66" in out, out)
rc, out = run("./deadlock.sh")
check("29.8: gdb shows two threads in stall.Mutex.lock via first_then_second and main in Thread.join", "2 #2 stall.Mutex.lock" in out and "2 #3 stall.first_then_second" in out and "1 #3 Thread.join" in out, out)

print("FAILED" if fails else "all checks passed")
sys.exit(1 if fails else 0)
