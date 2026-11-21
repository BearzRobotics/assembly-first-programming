#!/usr/bin/env python3
"""check_ch20.py - re-derive the Chapter 20 exercise answers (run `make` in the chapter directory first). GDB sessions go through Wine's
gdbserver (compatibility layer); the rest is static analysis of the PE files."""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "20-native-windows-debugging"))
os.chdir(CH)
failed = 0


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=CH, timeout=600)


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        if detail:
            print("      " + str(detail)[:500])


subprocess.run(["make", "-s"], cwd=CH, check=True, capture_output=True)
G = lambda script, exe, *args: sh(f"./wgdb.sh {script} {exe} {' '.join(args)}").stdout

# ex1
o = G("gdb/s1-entry.gdb", "out/dbgdemo.exe")
check("$1 = 1" in o and "0x14000152a <main+48>:" in o and "mov    %ecx,0x10(%rbp)" in o, "ex1: rcx = 1, [rsp] = main+48, the prologue spills ecx to 0x10(%rbp)", o)
# ex2
o = G("gdb/s2-watch.gdb", "out/dbgdemo.exe")
check("Old value = 100" in o and "New value = 118" in o and "samples/dbgdemo.c:33" in o, "ex2: counter 100 -> 118, reported at line 33", o)
check("exited with code 022" in o, "ex2: the exit status 18 is shown in octal (022)")
# ex3
u = sh("python3 -I unwind.py out/dbgdemo.exe total_weight").stdout
check("prolog size 8" in u and "ALLOC_SMALL 16" in u and "PUSH_NONVOL rbp" in u and "SET_FPREG" in u, "ex3: total_weight prolog 8: push rbp, set fpreg, alloc 16", u)
o = G("gdb/s8-unwind.gdb", "out/dbgdemo.exe")
check("$1 = 16" in o and "0x000000014000155c in main () at samples/dbgdemo.c:33" in o and "0x000000014000155c" in o, "ex3: rbp - rsp = 16, return address 0x14000155c is main", o)
# ex4
r = sh("./winerun.sh out/faults.exe div0")
check(r.returncode == 2 and r.stdout.strip() == "exception C0000094 flags 0 rip=image+0x1616", "ex4: div0 reports C0000094 at image+0x1616, status 2", r.stdout)
d = sh("llvm-objdump -d --no-show-raw-insn --start-address=0x140001616 --stop-address=0x140001618 out/faults.exe").stdout
check("idivl" in d, "ex4: the instruction at 0x1616 is idivl")
funcs = [(int(m.group(1), 16), int(m.group(2), 16), m.group(0)) for m in re.finditer(r"rva (0x[0-9a-f]+)\.\.(0x[0-9a-f]+)", sh("python3 -I unwind.py out/faults.exe").stdout)]
inside = [f for f in funcs if f[0] <= 0x1616 < f[1]]
names = sh("python3 -I unwind.py out/faults.exe").stdout
check(inside and re.search(r"function crash_divide  rva 0x%x" % inside[0][0], names) is not None, "ex4: the function containing 0x1616 is crash_divide (per .pdata)", names[:300])
# ex5
o = G("gdb/s5-dll.gdb", "out/host.exe")
check("$1 = 0" in o and "Value returned is $2 = 41" in o and "$3 = 1" in o and "out/plug.dll" in o, "ex5: calls 0 then 1; first call returns 41; plug.dll listed", o)
r = sh("./winerun.sh out/host.exe")
check(r.stdout.strip() == "host: scale(4)=41 scale(5)=52", "ex5: the two calls return 41 and 52", r.stdout)
pu = sh("python3 -I unwind.py out/plug.dll plug_scale").stdout
check("function plug_scale" in pu, "ex5: plug_scale has an entry in plug.dll's .pdata", pu)
# ex6
o = G("gdb/s7-swallow.gdb", "out/faults.exe", "av")
check(o.count("0x1400015eb <crash_write+20>") == 2 and o.count("Program received signal SIGSEGV") == 2, "ex6: with nopass the same instruction faults again at the same address", o)
# challenge
res = {}
for k in range(10):
    r = sh(f"./winerun.sh out/crashme.exe {k}")
    res[k] = (r.returncode, r.stdout.strip())
expect = {3: "exception C0000005 rip=image+0x151E", 7: "exception C0000094 rip=image+0x1534"}
check(all(res[k] == (2, expect[k]) for k in expect), "challenge: 3 -> C0000005 at 0x151E, 7 -> C0000094 at 0x1534", res)
check(res[9][0] == 2 and res[9][1].startswith("exception E0000009 rip=image+0x") and int(res[9][1].split("+0x")[1], 16) > 0x100000, "challenge: 9 -> E0000009, offset outside the image (Wine's RaiseException)", res[9])
check(all(res[k][0] == 0 and res[k][1].startswith("result") for k in (0, 1, 2, 4, 5, 6, 8)), "challenge: 0,1,2,4,5,6,8 run normally", res)
u = sh("python3 -I unwind.py out/crashme.exe").stdout
rng = [(int(a, 16), int(b, 16)) for a, b in re.findall(r"rva (0x[0-9a-f]+)\.\.(0x[0-9a-f]+)", u)]
check(any(a == 0x14f5 and b == 0x1566 for a, b in rng), "challenge: .pdata has a range 0x14f5..0x1566 (stage_c)", u)
check(0x14f5 <= 0x151E < 0x1566 and 0x14f5 <= 0x1534 < 0x1566, "challenge: both faulting offsets lie in that range")
g = sh("gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'info address stage_c' -ex 'info address stage_b' -ex 'info address stage_a' out/crashme-sym.exe 2>&1").stdout
check("0x1400014f5" in g and "0x140001566" in g and "0x140001584" in g, "challenge: the twin with names puts stage_c, stage_b, stage_a at 0x14f5, 0x1566, 0x1584", g)
chain = G("../../exercises/solutions/ch20/challenge-chain.gdb", "out/crashme.exe", "0")
rets = [int(x, 16) for x in re.findall(r"\t(0x[0-9a-f]{16})", chain)]
ok = len(rets) == 3 and 0x1400015a1 <= rets[0] < 0x140001616 and 0x140001584 <= rets[1] < 0x1400015a1 and 0x140001566 <= rets[2] < 0x140001584
check(ok, "challenge: return addresses at the entries of stage_a, stage_b, stage_c lie in main, stage_a, stage_b", chain)
# doc
check("--no-start" in sh("man winedbg 2>/dev/null").stdout, "doc 1: man winedbg documents --no-start")
check("nopass" in sh("gdb -batch -nx -ex 'help handle' 2>&1").stdout, "doc 3: gdb help handle documents nopass")
o = G("gdb/s3-api.gdb", "out/dbgdemo.exe")
check("0x0000000000000000" in o and "$1 = 33" in o and '"sum=18 counter=118 weight=0.875\\r\\n"' in o, "doc 2: arguments in r8/rdx and the fifth at rsp+0x20 (above 32 bytes of shadow space)", o)

# ---- the Windows transcripts: stored and pinned in the README; re-captured and compared only when a Windows guest is configured
sys.path.insert(0, os.path.join(CH, "..", "19-building-a-windows-analysis-environment"))
import winvm  # noqa: E402
if winvm.available():
    import tempfile
    sys.path.insert(0, CH)
    import capture_windows
    tmp2 = tempfile.mkdtemp(prefix="ch19-win-")
    fresh = capture_windows.capture(tmp2)
    for name, text in fresh.items():
        stored = open(os.path.join(CH, "transcripts", name)).read()
        check(stored == text, f"windows: transcript {name} equals a fresh capture", text[:400])
else:
    print("skip  windows transcripts: no Windows guest configured (WINSSH, WINSCP, WINDEST); the stored transcripts are checked by the prose test")
for name in ("windows-triple.txt", "windows-fault.txt", "windows-seh.txt", "windows-dll.txt", "windows-writefile.txt", "windows-run.txt"):
    s = open(os.path.join(CH, "transcripts", name)).read()
    check(len(s) > 20, f"windows: stored transcript {name} exists")
check("faults!crash_write+0x14" in open(os.path.join(CH, "transcripts", "windows-fault.txt")).read() and "dbgdemo!main+0x30" in open(os.path.join(CH, "transcripts", "windows-triple.txt")).read(),
      "windows: cdb and GDB agree on crash_write+20 and main+48 (0x14 and 0x30)")
check("rip=image+0x15EB" in open(os.path.join(CH, "transcripts", "windows-run.txt")).read(), "windows: native Windows reports the same fault offset 0x15EB as Wine")

print("FAIL" if failed else "all pass")
sys.exit(1 if failed else 0)
