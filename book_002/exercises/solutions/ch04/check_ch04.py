#!/usr/bin/env python3
"""check_ch04.py - re-derive the Chapter 4 solutions from the samples (run `make` in the chapter first)."""
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "04-reading-disassembly")
os.chdir(CH)
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, **k):
    r = subprocess.run(cmd, capture_output=True, text=True, **k)
    return r.stdout + r.stderr


# ex1: the structure of classify: two conditional and two unconditional jumps, the unconditional ones to the pop rbp
dis = run("./show.sh", "out/funcs_o0", "classify")
jcc = re.findall(r"\s(j(?!mp)\w+)\s", dis)
jmps = re.findall(r"\sjmp\s+([0-9a-f]+)", dis)
pop = re.search(r"([0-9a-f]+):\s+pop\s+rbp", dis).group(1)
check(sorted(jcc) == ["jne", "jns"] and len(jmps) == 2 and set(jmps) == {pop}, "ex1: classify has jns and jne, and two jmps to the pop rbp at the end")
check(run("./out/funcs_o0").splitlines()[2] == "classify(-5) = -1", "ex1: classify(-5) is -1")
# ex2
dis = run("./show.sh", "out/funcs_o1", "scale")
check("lea    eax,[rdi+rdi*4]" in dis and "lea    eax,[rax+rax*1+0x7]" in dis, "ex2: the two lea instructions of scale at -O1")
check(all(int(run("./out/funcs_o1").splitlines()[3].split("= ")[1]) == 6 * 10 + 7 for _ in (0,)), "ex2: scale(6) = 67 = 10 * 6 + 7")
# ex3 is checked in check_chapter.py (the jump table maps cases 0..6 to Mon..Sun); here case 3 in particular
out = run(sys.executable, "-I", "jumptable.py", "out/funcs_o1", "0x402088", "7").splitlines()
target3 = int(out[3].split("jumps to ")[1], 16)
dis = run("./show.sh", "out/funcs_o1", "day_name")
check(re.search(rf"\s{target3:x}:\s+mov\s+eax,0x402010", dis) is not None, f"ex3: case 3 goes to {target3:#x}, which loads the string at 0x402010")
check(b"Thu\0" in open("out/funcs_o1", "rb").read() and run("./out/funcs_o1").count("Wed") == 1, "ex3: the string Thu is in .rodata")
# ex4: twelve calls, alternating own and library
o = run(sys.executable, "-I", os.path.join(HERE, "ex4-calls-in-main.py"), "out/funcs_o1_stripped").splitlines()
kinds = ["library" if "library" in l else "own" for l in o]
check(len(o) == 12 and kinds == ["own", "library"] * 6, "ex4: main makes 12 calls, alternating the program's own functions and the PLT")
check(len({l.split()[2] for l in o if "library" in l}) == 1, "ex4: all six library calls go to the same PLT stub")
# ex5
att = run("./show.sh", "out/funcs_o0", "sum_to", "att")
check("movl   $0x1,-0x8(%rbp)" in att and "add    %eax,-0x4(%rbp)" in att and "cmp    -0x14(%rbp),%eax" in att, "ex5: the three AT&T lines")
# challenge: the stripped binary's functions found from main, each with its signature instruction(s)
m = re.search(r"main is at (0x[0-9a-f]+)", run(sys.executable, "-I", "findmain.py", "out/mystery")).group(1)
mn = int(m, 16)
text = run("objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={mn:#x}", f"--stop-address={mn + 600:#x}", "out/mystery")
calls = [int(t, 16) for t in re.findall(r"call\s+([0-9a-f]+)", text)]
own = [t for t in calls if t >= 0x401100]            # addresses in .text, not the PLT
check(len(set(own)) >= 4, f"challenge: main calls at least four distinct own functions ({len(set(own))} found)")
sig = {"a": ["and    edi,eax", "lea    eax,[rdi-0x1]"], "b": ["idiv   esi"], "c": ["shl    ecx,0x5", "sub    ecx,eax"], "d": ["cmovs", "cmovg"]}
found = {}
for t in sorted(set(own)):
    d = run("objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={t:#x}", f"--stop-address={t + 80:#x}", "out/mystery")
    for k, s in sig.items():
        if all(x in d for x in s) and k not in found:
            found[k] = t
check(sorted(found) == ["a", "b", "c", "d"], f"challenge: the signature instructions of the four functions are found in four functions called from main ({sorted(found)})")
# the key (unstripped) agrees with the stripped binary
check(run("./out/mystery", "a", "255") == run("./out/mystery_key", "a", "255") == "8\n", "challenge: stripped and unstripped builds give the same answers")
# doc
with tempfile.TemporaryDirectory() as t:
    for name, want in (("doc1-lea-flags", 1), ("doc1b-add-flags", 0)):
        subprocess.run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-o", f"{t}/x.o", os.path.join(HERE, name + ".asm")], check=True)
        subprocess.run(["ld", "-o", f"{t}/x", f"{t}/x.o"], check=True)
        check(subprocess.run([f"{t}/x"]).returncode == want, f"doc 1: {name} exits {want}")
enc = run("sh", "-c", "echo endbr64 | llvm-mc -triple=x86_64-linux-gnu --show-encoding")
check("[0xf3,0x0f,0x1e,0xfa]" in enc, "doc 2: endbr64 encodes as f3 0f 1e fa")
dis = run("./show.sh", "out/funcs_o0", "max3")
check("sub    rsp" not in dis, "doc 3: max3 (a leaf) has no sub rsp: it uses the red zone")
check(re.search(r"mov\s+eax,0x0\n\s+[0-9a-f]+:\s+call\s+[0-9a-f]+ <printf@plt>", run("./show.sh", "out/funcs_o0", "main")) is not None, "doc 3: main sets eax (al) to 0 before call printf")
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
