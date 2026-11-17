#!/usr/bin/env python3
"""check_ch26.py - re-derive the answers to the Chapter 26 exercises from the built samples (run from anywhere; builds the chapter first).
Needs gcc, upx, gdb, binutils, unshare; the stripped-static checks use out/keycheck.functions (made by `make test`: Ghidra headless)."""
import hashlib, itertools, os, random, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "26-difficult-samples"))
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(cmd, **k):
    return subprocess.run(cmd, capture_output=True, text=True, cwd=CH, timeout=600, **k)


subprocess.run(["make", "-s", "-C", CH, "all", "out/keycheck.functions"], check=True, capture_output=True)
sys.path.insert(0, HERE); sys.path.insert(0, CH)
import ex6_keygen, challenge_vm2, vmsolve, vmtools

# ---- ex1: main, the string and the comparison in the stripped static program
e = re.search(r"Entry point address:\s+(0x[0-9a-f]+)", run(["readelf", "-h", "out/keycheck"]).stdout).group(1)
start = run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={e}", f"--stop-address={int(e, 16) + 40:#x}", "out/keycheck"]).stdout
main = int(re.search(r"mov\s+rdi,(0x[0-9a-f]+)", start).group(1), 16)
sym = int(re.search(r"([0-9a-f]+) T main", run(["nm", "out/keycheck_sym"]).stdout).group(1), 16)
check(main == sym == 0x4018a5, "ex1: main is at %#x (from _start's mov rdi; nm of the unstripped twin agrees)" % main)
dis = run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={main:#x}", f"--stop-address={main + 0x60:#x}", "out/keycheck"]).stdout
lea = [int(m, 16) for m in re.findall(r"lea\s+rsi,\[rip\+0x[0-9a-f]+\]\s+# (?:0x)?([0-9a-f]+)", dis)][0]
elf = open(os.path.join(CH, "out/keycheck"), "rb").read()
ro = run(["readelf", "-SW", "out/keycheck"]).stdout
va, off = (int(x, 16) for x in re.search(r"\]\s+\.rodata\s+PROGBITS\s+([0-9a-f]+)\s+([0-9a-f]+)", ro).groups())
check(elf[off + lea - va:].split(b"\0")[0] == b"ember-37", "ex1: argv[1] is compared with the string at %#x: ember-37" % lea)
plt = int(re.search(r"call\s+(?:0x)?([0-9a-f]+)\n", dis).group(1), 16)
full = run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", "out/keycheck"]).stdout
syms = run(["nm", "out/keycheck_sym"]).stdout
stub = run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", "--start-address=0x401120", "--stop-address=0x40112a", "out/keycheck"]).stdout
slot = re.search(r"jmp\s+QWORD PTR \[rip\+0x[0-9a-f]+\]\s+# (?:0x)?([0-9a-f]+)", stub).group(1)
irel = re.search(r"([0-9a-f]+)\s+[0-9a-f]+ R_X86_64_IRELATIVE\s+4130d0", run(["readelf", "-rW", "out/keycheck"]).stdout).group(1)
check(f"{plt:x}" == "401120" and slot == "4b0080" and irel.lstrip("0") == slot and re.search(r"4130d0 i strcmp", run(["nm", "out/keycheck_sym"]).stdout) is not None,
      "ex1: the call goes to the stub 0x401120, which jumps through the slot 0x%s; the IRELATIVE relocation of that slot names the resolver 0x4130d0 (nm of the twin: 'i strcmp')" % slot)

# ---- ex2: a better reference
r1 = run([sys.executable, "sigmatch.py", "out/keycheck", "out/keycheck.functions", "out/ref_sym"]).stdout
r2 = run([sys.executable, "sigmatch.py", "out/keycheck", "out/keycheck.functions", "out/keycheck_sym"]).stdout
p1, p2 = (int(re.search(r"\((\d+)%\)", r).group(1)) for r in (r1, r2))
check(p1 < 60 and p2 > 90, "ex2: ref_sym names %d%%, the program's own twin names %d%% (identical code at identical addresses: the data references match too)" % (p1, p2))

# ---- ex3: is keycheck_bent packed? four observations, unpack without upx, find the key
readelf = run(["readelf", "-SW", "out/keycheck_bent"]).stderr + run(["readelf", "-SW", "out/keycheck_bent"]).stdout
loads = re.findall(r"LOAD\s+0x[0-9a-f]+\s+0x([0-9a-f]+)\s+\S+\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)", run(["readelf", "-lW", "out/keycheck_bent"]).stdout)
data = open(os.path.join(CH, "out/keycheck_bent"), "rb").read()
import math
ent = -sum(c / len(data) * math.log2(c / len(data)) for c in [data.count(bytes([x])) for x in range(256)] if c)
check("no sections" in readelf.lower() or "There are no sections" in readelf, "ex3: obs 1: no section headers")
check(len(loads) == 2 and int(loads[0][2], 16) > 100 * int(loads[0][1], 16), "ex3: obs 2: the first LOAD segment has FileSiz 0x%s and MemSiz 0x%s (room to unpack into)" % (loads[0][1], loads[0][2]))
check(ent > 7.5 and b"ember" not in data, "ex3: obs 3: entropy %.2f and no ember/access strings" % ent)
up = run(["upx", "-d", "-q", "-o", "out/keycheck_bent_unpacked", "out/keycheck_bent"])
check("not packed by UPX" in up.stdout + up.stderr, "ex3: obs 4: `upx -d` refuses (NotPackedException) although the file runs")
g = run(["gdb", "-q", "-batch", "-x", "unpack.gdb", "--args", "out/keycheck_bent", "ember-37"])
cmp = run([sys.executable, "compare_dump.py"]).stdout
check(cmp.count("identical") == 2, "ex3: the memory dump has the original's .text and .rodata byte for byte")
check(b"ember-37" in open(os.path.join(CH, "out/dump_rodata.bin"), "rb").read(), "ex3: the key ember-37 is in the dump")

# ---- ex4: the stripped guard under gdb, found without symbols
main = int(run([sys.executable, os.path.join(CH, "..", "04-reading-disassembly", "findmain.py"), "out/antidebug_s"]).stdout.split()[-1], 16)
dis = run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={main:#x}", f"--stop-address={main + 0x40:#x}", "out/antidebug_s"]).stdout
calls = [int(c, 16) for c in re.findall(r"call\s+(?:0x)?([0-9a-f]+)", dis)][:3]
symmain = run(["nm", "out/antidebug"]).stdout
twin = {p[2]: int(p[0], 16) for p in (l.split() for l in symmain.splitlines()) if len(p) == 3}
check(calls == [twin["check_tracerpid"], twin["check_parent"], twin["check_traceme"]], "ex4: the first three calls of main are tracerpid %#x, parent %#x, traceme %#x (the order of the source)" % tuple(calls))
script = tempfile.mktemp(suffix=".gdb")
open(script, "w").write("set pagination off\nset debuginfod enabled off\n" + "".join(f"break *{c:#x}\ncommands\n  silent\n  return (int)0\n  continue\nend\n" for c in calls) + "run\n")
out = run(["gdb", "-q", "-batch", "-x", script, "--args", "out/antidebug_s"]).stdout
plain = run(["gdb", "-q", "-batch", "-ex", "set debuginfod enabled off", "-ex", "run", "out/antidebug_s"]).stdout
check("watched" in plain and "clean: token=ZX-4711" in out, "ex4: under gdb it refuses; with breakpoints at the three calls it prints its token")

# ---- ex5: the state graph
g = run([sys.executable, "flatgraph.py"]).stdout
expected = "0->1 1->2 1->8 2->3 2->4 3->6 4->5 4->8 5->6 6->7 7->1"
check(f"edges: {expected}" in g and "states never seen: [9]" in g, "ex5: edges %s; state 9 (the opaque predicate's dead branch) is never reached" % expected)
inputs = ["", "a", "1", "a1", "9z", "ab cd", "7" * 40, "x" * 120, "!", "Zz09"] + ["".join(random.Random(i).choice("ab09Z !") for _ in range(i % 9)) for i in range(40)]
same = all(run(["./out/plain", t]).stdout == run(["./out/flat", t]).stdout for t in inputs)
check(same, "ex5: plain and flat print the same on %d inputs" % len(inputs))

# ---- ex6: a key for selfmod
keys = ex6_keygen.keys(2)
ok = all(run(["./out/selfmod", k]).stdout.strip() == "selfmod: key accepted" for k in keys) and "lotus-12" not in keys
check(ok, "ex6: keys %s are accepted by selfmod (not lotus-12)" % keys)
check(run(["./out/selfmod", "lotus-12"]).stdout.strip() == "selfmod: key accepted", "ex6: the original key lotus-12 is accepted too")

# ---- ex7 and the challenge
check(vmsolve.solve(os.path.join(CH, "out/vm1"), "0=loadin,1=xori,2=addi,3=eq,4=end") == "mosaic-5" and run(["./out/vm1", "mosaic-5"]).stdout.strip() == "vm: key accepted",
      "ex7: vm1's key is mosaic-5 (eight equations ((c ^ a) + b) mod 256 == t)")
opmap, key = challenge_vm2.run(os.path.join(CH, "out/vm2"))
check(opmap == "0=eq,1=roli,2=end,3=addi,4=xori,5=loadin" and key == "quartz-9" and run(["./out/vm2", key]).stdout.strip() == "vm: key accepted",
      "challenge: vm2 opcodes %s; the key is %s" % (opmap, key))

# ---- documentation exercise
src = """#include <stdio.h>
#include <string.h>
#include <sys/ptrace.h>
int main(void) {
    ptrace(PTRACE_TRACEME, 0, 0, 0);
    FILE *f = fopen("/proc/self/status", "r");
    char l[200];
    while (fgets(l, sizeof l, f)) if (!strncmp(l, "TracerPid", 9)) fputs(l, stdout);
    return 0;
}
"""
d = tempfile.mkdtemp(); open(d + "/t.c", "w").write(src); subprocess.run(["gcc", "-o", d + "/t", d + "/t.c"], check=True)
tp = int(re.search(r"TracerPid:\s+(\d+)", subprocess.run([d + "/t"], capture_output=True, text=True).stdout).group(1))
check(tp == os.getpid(), "doc 1: after a successful PTRACE_TRACEME the parent (pid %d) is the TracerPid (%d)" % (os.getpid(), tp))
l1, l2 = run(["upx", "-l", "out/keycheck_upx"]), run(["upx", "-l", "out/keycheck_bent"])
t1, t2 = run(["upx", "-t", "out/keycheck_upx"]), run(["upx", "-t", "out/keycheck_bent"])
check("735512 ->    265500" in l1.stdout and "Tested 1 file" in t1.stdout and "not packed by UPX" in l2.stdout + l2.stderr + t2.stdout + t2.stderr,
      "doc 2: upx -l shows 735512 -> 265500 for the packed file; both -l and -t refuse the bent one (not packed by UPX)")
safe = run(["./safe-run.sh", "python3", "-c", "import socket; socket.create_connection(('127.0.0.1', 9), 1)"])
check("Network is unreachable" in safe.stderr, "§26.1: safe-run.sh leaves the program without a network")
print("ALL PASS" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
