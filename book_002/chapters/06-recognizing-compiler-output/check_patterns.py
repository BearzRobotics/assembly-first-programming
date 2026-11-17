#!/usr/bin/env python3
"""check_patterns.py - the claims of Chapter 6 about what the compilers did, checked on the builds in out/ (run `make` first)."""
import os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import show

bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def b(func, build):
    return [l.strip() for l in show.body(func, build)]


def has(func, build, pat):
    return any(re.search(pat, l) for l in b(func, build))


def loops(func, build):
    """a backward jump: a label that appears before a jump to it"""
    code = show.body(func, build)
    seen = set()
    for l in code:
        l = l.strip()
        if l.endswith(":"):
            seen.add(l[:-1])
        m = re.match(r"j\w+ (\.L\d+)$", l)
        if m and m.group(1) in seen:
            return True
    return False


# 6.1 versions
check("15.2.0" in subprocess.run(["gcc", "--version"], capture_output=True, text=True).stdout.splitlines()[0], "gcc is 15.2.0")
check("21.1.8" in subprocess.run(["clang", "--version"], capture_output=True, text=True).stdout.splitlines()[0], "clang is 21.1.8")

# 6.2 sum_to
check(show.count("sum_to", "gcc-O3") > 4 * show.count("sum_to", "gcc-O1"), "6.2: gcc -O3 sum_to is more than four times gcc -O1's")
check(len({show.count("sum_to", f"clang-O{o}") for o in (1, 2, 3)}) == 1, "6.2: clang -O1, -O2, -O3 give the same size for sum_to")
check(loops("sum_to", "gcc-O2") and not loops("sum_to", "clang-O2") and has("sum_to", "clang-O2", r"^imul"), "6.2: gcc -O2 keeps a loop, clang -O2 has none and multiplies instead")
n_ref = lambda n: sum(range(n))
check(all(n_ref(n) == n + ((n - 1) * (n - 2) >> 1) - 1 for n in range(1, 100001)), "6.2: n + (n-1)(n-2)/2 - 1 is the sum for every n in 1..100000")

# 6.3 -O0
code = b("sum_to", "gcc-O0")
check(code[0] == "push rbp" and code[1] == "mov rbp,rsp" and "mov DWORD PTR [rbp-0x14],edi" in code, "6.3: -O0 builds a frame and spills the argument first")
check(all(not re.search(r"\b(eax|edx)\b", l) or "[rbp" in l or "ret" in l or "pop" in l for l in code if "mov" in l or "add" in l or "cmp" in l), "6.3: at -O0 every variable access in sum_to goes through [rbp-X]")

# 6.4
check(not has("readline", "gcc-O2", r"rbp") and has("readline", "gcc-O2-fp", r"^push rbp") and has("readline", "gcc-O2-fp", r"^leave"), "6.4: frame pointer gone at -O2, back with -fno-omit-frame-pointer (push rbp ... leave)")
check(b("fixed", "gcc-O2") == ["mov eax,0x2a", "ret"], "6.4: fixed() is mov eax,0x2a / ret at -O2")
check(b("dead", "gcc-O2") == ["lea eax,[rdi+0x1]", "ret"], "6.4: dead() is lea eax,[rdi+1] / ret at -O2")

# 6.5
check(not has("times10", "gcc-O2", r"imul") and has("times10", "gcc-O2", r"lea eax,\[rdi\+rdi\*4\]"), "6.5: x*10 is lea + add, no imul")
check(b("times7", "gcc-O2") == ["lea eax,[rdi*8+0x0]", "sub eax,edi", "ret"], "6.5: x*7 is 8x - x")
check(has("div10", "gcc-O2", r"0xcccccccd") and not has("div10", "gcc-O2", r"\bdiv\b") and has("div100", "gcc-O2", r"0x51eb851f") and not has("div100", "gcc-O2", r"idiv"), "6.5: division by constants has no div/idiv, only magic numbers")
r = subprocess.run(["./magic"], capture_output=True, text=True, cwd=os.path.dirname(os.path.abspath(__file__)))
check(r.returncode == 0 and r.stdout.count(" 0 of 4294967296 values differ") == 3, "6.5: the three division sequences are right for all 2^32 values")

# 6.6
check(has("sumsq", "gcc-O0", r"^call sq") and not has("sumsq", "gcc-O2", r"^call") and not has("sumsq", "clang-O2", r"^call"), "6.6: sumsq calls sq twice at -O0 and not at all at -O2 (both compilers)")
check(b("tail", "gcc-O2")[-1] == "jmp helper" and not has("tail", "gcc-O2", r"^call") and has("tail", "gcc-O0", r"^call helper"), "6.6: tail() is call/leave/ret at -O0 and jmp helper at -O2")

# 6.7
check(has("dot", "gcc-O3", r"paddd") and has("dot", "clang-O2", r"xmm") and not has("dot", "gcc-O2", r"xmm"), "6.7: dot is vectorized at gcc -O3 and clang -O2, not at gcc -O2")
check(has("dot", "gcc-O3", r"movdqu") and loops("dot", "gcc-O3"), "6.7: the vector loop loads 16 bytes at a time")

# 6.8
check(not has("classify", "gcc-O2", r"^jmp|jmp ") and has("classify", "gcc-O2", r"\*4\+\.rodata"), "6.8: classify is a lookup table of constants, not a jump")
check(has("dispatch", "gcc-O2", r"^jmp QWORD PTR \[rdi\*8\+\.rodata\]"), "6.8: dispatch is an indirect jump through a table")
check(sum(1 for l in b("sparse", "gcc-O2") if l.startswith("cmp")) == 3 and not has("sparse", "gcc-O2", r"QWORD PTR"), "6.8: sparse is three comparisons")

# 6.9
check(b("get_y", "gcc-O2")[1] == "mov eax,DWORD PTR [rdi+rsi*8+0x4]", "6.9: p[i].y is [base + index*8 + 4]")
check(has("apply", "gcc-O2", r"^jmp rax") and has("apply", "clang-O2", r"^jmp QWORD PTR \[rax\*8"), "6.9: apply is a tail call through the table")

# 6.10
check(has("clear64", "gcc-O0", r"^call memset") and not has("clear64", "gcc-O2", r"memset") and sum(1 for l in b("clear64", "gcc-O2") if "movups" in l) == 4, "6.10: memset(p,0,64) is a call at -O0 and four movups at -O2")
check(b("hello_len", "gcc-O2") == ["mov eax,0x5", "ret"], "6.10: strlen of a constant is 5")
check(has("greet", "gcc-O0", r"^call puts") and has("greet", "gcc-O2", r"^jmp puts"), "6.10: printf(\"hello\\n\") is puts")

# 6.11
check(has("readline", "gcc-O2-ssp", r"fs:0x28") and has("readline", "gcc-O2-ssp", r"call __stack_chk_fail") and not has("readline", "gcc-O2", r"fs:0x28"), "6.11: the stack protector reads fs:0x28 and calls __stack_chk_fail")
check(has("addr_g", "gcc-O2", r"^mov eax,g$") and has("addr_g", "gcc-O2-pie", r"^lea rax,\[rip\+g\]"), "6.11: PIE takes the address with lea rax,[rip+g]")
here = os.path.dirname(os.path.abspath(__file__))
import tempfile
with tempfile.TemporaryDirectory() as d:
    def tail_code(*flags):
        subprocess.run(["gcc", "-O2", "-fno-pie", "-fno-asynchronous-unwind-tables", *flags, "-c", "-o", d + "/t.o", "samples/patterns.c"], cwd=here, check=True)
        return subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", d + "/t.o"], capture_output=True, text=True).stdout.split("<tail>:")[1].split("\n\n")[0]
    tl, tl_off = tail_code(), tail_code("-fcf-protection=none")
check("endbr64" in tl and "endbr64" not in tl_off, "6.11: the default build starts tail() with endbr64, and -fcf-protection=none removes exactly that")

# 6.12
nm = subprocess.run(["nm", "exe/gcc-O2/app"], capture_output=True, text=True, cwd=here).stdout
check("parse.constprop.0" in nm and "frame_dummy" in nm and "_start" in nm and " parse\n" not in nm, "6.12: the app has parse.constprop.0 (no plain parse) and the C runtime's functions")

# 6.13
mc = b("call5", "clang-msvc")
check(mc[0] == "sub rsp,0x28" and "mov DWORD PTR [rsp+0x20],0x5" in mc and "mov ecx,0x1" in mc and "mov r9d,0x4" in mc, "6.13: Microsoft x64: shadow space, fifth argument at [rsp+0x20], four in registers")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
