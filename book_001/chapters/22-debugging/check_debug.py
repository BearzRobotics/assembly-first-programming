# check_debug.py - the Chapter 22 programs and techniques, run for real: a watchpoint, a conditional breakpoint,
# a crash and its core file, the two deliberate traps, and input shrinking. (LLDB commands go in a command file and
# run with  lldb -b -s FILE : commands given with -o are skipped after a signal stop.)
import glob, os, re, shutil, subprocess, sys, tempfile
fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra)); fail += 0 if ok else 1

def lldb(commands, *args):
    with tempfile.NamedTemporaryFile("w", suffix=".lldb", delete=False) as f:
        f.write("\n".join(commands) + "\n")
    try:
        p = subprocess.run(["lldb", "-b", "-s", f.name, *args], capture_output=True, text=True, timeout=90)
    finally:
        os.unlink(f.name)
    return p.stdout + p.stderr

check(subprocess.run(["./deposit"]).returncode == 150, "deposit: five deposits of 10 onto 100 exit with status 150")
check(subprocess.run(["./trap"]).returncode == -5 and subprocess.run(["./trap", "x"]).returncode == -4,
      "trap: int3 ends the program with SIGTRAP (5), ud2 with SIGILL (4)")

if shutil.which("lldb"):
    out = lldb(["process launch --stop-at-entry", "watchpoint set expression -w write -s 4 -- &balance"] + ["c"] * 6 + ["kill"], "./deposit")
    values = re.findall(r"new value: 0x[0-9a-f]{8}([0-9a-f]{8})", out)
    check([int(v, 16) for v in values[-5:]] == [110, 120, 130, 140, 150] and out.count("stop reason = watchpoint 1") == 5,
          "watchpoint on balance: five stops, new values 110 120 130 140 150, each in deposit", out[-900:])
    out = lldb(['breakpoint set -n deposit -K false -c "$ecx == 2"', "process launch", "p/d $ecx", "x/dw &balance", "kill"], "./deposit")
    check("(unsigned int) 2" in out and "0x00402000: 130" in out, "conditional breakpoint: stop in deposit when ecx == 2, balance is 130 at that moment", out[-600:])

    with tempfile.TemporaryDirectory() as d:
        shutil.copy("crash", d)
        r = subprocess.run(["sh", "-c", "ulimit -c unlimited; ./crash"], cwd=d, capture_output=True)
        cores = glob.glob(os.path.join(d, "core*"))
        if not cores and open('/proc/sys/kernel/core_pattern').read().startswith("|"):
            print("skip  core file: core_pattern pipes crashes to a handler (apport on Ubuntu), so no core file is written here (check with: sudo sysctl kernel.core_pattern=core)")
            cores = None
        else:
            check(r.returncode == 139 and len(cores) == 1, "crash: SIGSEGV (exit status 139) leaves a core file", f"{r.returncode} {cores} (core_pattern: {open('/proc/sys/kernel/core_pattern').read().strip()})")
        if cores:
            out = lldb(["bt", "register read rdi", "disassemble -s $pc -c 1", "x/dw &table"], "-c", cores[0], os.path.join(d, "crash"))
            check("SIGSEGV: address not mapped to object (fault address=0x7ffff000000c)" in out and "rdi = 0x0000000000000003" in out
                  and "movl   %edi, (%rax,%rdi,4)" in out and "0x00402000: 10" in out,
                  "core file: LLDB shows the signal, the fault address, rdi = 3, the faulting store, and the table's data", out[-900:])
else:
    print("skip  lldb is not installed: watchpoint, breakpoint, and core file checks")

sys.path.insert(0, ".")
ring_in = subprocess.run(["python3", "-I", "../15-data-structures/fuzz_ring.py", "400"], capture_output=True, text=True).stdout
with tempfile.NamedTemporaryFile("w", suffix=".in", delete=False) as f:
    f.write(ring_in)
p = subprocess.run(["python3", "-I", "shrink.py", "../../debugging/broken/15-ring-six/broken", "../../debugging/solutions/15-ring-six/model.py", f.name], capture_output=True, text=True)
os.unlink(f.name)
small = p.stdout.splitlines()
check(len(ring_in.splitlines()) == 400 and 1 <= len(small) <= 6 and small[-1] == "p" and all(l.startswith("e ") for l in small[:-1]),
      f"shrink.py: a 400-line failing input for the six-slot ring shrinks to {len(small)} lines ({', '.join(small)})", p.stderr + p.stdout)
# --chars: a planted bug in the bracket checker (Exercise 3) shrinks from 500 random lines to the 2 characters "[]"
with tempfile.TemporaryDirectory() as d:
    asm = "../../exercises/solutions/ch22/ex3-brackets-bug.asm"
    lib = "../../projects/ose-character-manager/lib/"
    subprocess.run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-I", lib, asm, "-o", d + "/b.o"], check=True)
    subprocess.run(["ld", "-o", d + "/b", d + "/b.o"], check=True)
    big = subprocess.run(["python3", "-I", "../15-data-structures/fuzz_brackets.py", "500"], capture_output=True, text=True).stdout
    open(d + "/in", "w").write(big)
    p = subprocess.run(["python3", "-I", "shrink.py", "--chars", d + "/b", "../15-data-structures/model_brackets.py", d + "/in"], capture_output=True, text=True)
    check(p.stdout.strip() == "[]", "shrink.py --chars: a planted bug in the bracket checker shrinks from 500 lines to the two characters [] ", p.stderr + p.stdout)
sys.exit(1 if fail else 0)
