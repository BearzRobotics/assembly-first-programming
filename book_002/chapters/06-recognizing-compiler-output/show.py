#!/usr/bin/env python3
"""show.py FUNCTION BUILD [BUILD ...]  - print the machine code of one function from out/BUILD/patterns.o (BUILD = gcc-O2, clang-O0, ...).
objdump -d -r, with the addresses and the instruction bytes removed, a jump target written as .L<n> and a relocated call or data
reference written with its symbol (call puts, lea rax, g), so that only the instructions are left.
   show.py --count FUNCTION BUILD       print just the number of instructions
   show.py --table FUNCTION             one line per build: instruction count (gcc and clang, O0 ... Os)"""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
OPTS = ["O0", "O1", "O2", "O3", "Os"]


def body(func, build, obj=None):
    obj = obj or ("win.o" if build.endswith("msvc") else "mystery.o" if re.fullmatch(r"m\d", func) else "challenge.o" if re.fullmatch(r"c\d", func) else "patterns.o")
    path = os.path.join(HERE, "out", build, obj)
    text = subprocess.run(["objdump", "-d", "-r", "-M", "intel", "--no-show-raw-insn", path], capture_output=True, text=True, check=True).stdout
    m = re.search(r"^[0-9a-f]+ <%s>:\n(.*?)(?=^\n|\Z)" % re.escape(func), text, re.M | re.S)
    if not m:
        sys.exit(f"no function {func} in {build}")
    lines = m.group(1).rstrip("\n").split("\n")
    ins = []                         # (address, text, relocation or None)
    for l in lines:
        r = re.match(r"\s+[0-9a-f]+:\s+(R_X86_64_\w+|IMAGE_REL_AMD64_\w+)\s+(\S+)", l)
        if r and ins:
            ins[-1] = (ins[-1][0], ins[-1][1], r.group(2))
            continue
        i = re.match(r"\s+([0-9a-f]+):\s+(.*)$", l)
        if i:
            ins.append((int(i.group(1), 16), i.group(2).strip(), None))
    targets = {}
    for a, t, rel in ins:                                   # jump targets inside this function (no relocation: resolved by the assembler)
        j = re.match(r"j\w+\s+([0-9a-f]+) <([^>+]*)(?:\+(0x[0-9a-f]+))?>$", t)
        if j and not rel and j.group(2) == func:
            targets[int(j.group(1), 16)] = None
    for n, a in enumerate(sorted(targets)):
        targets[a] = f".L{n}"
    out = []
    for a, t, rel in ins:
        if a in targets:
            out.append(f"{targets[a]}:")
        j = re.match(r"(j\w+|call)\s+([0-9a-f]+) <([^>+]*)(?:\+(0x[0-9a-f]+))?>$", t)
        if j and rel:                                       # a call or jump through a relocation: write the symbol
            t = f"{j.group(1)} {re.sub(r'[-+]0x[0-9a-f]+$', '', rel)}"
        elif j and j.group(3) == func:                      # a jump inside the function
            t = f"{j.group(1)} {targets.get(int(j.group(2), 16), j.group(2))}"
        elif j:                                             # a call to another function of the same object file
            t = f"{j.group(1)} {j.group(3)}"
        elif rel:
            rel = re.sub(r"[-+]0x[0-9a-f]+$", "", rel)
            t = re.sub(r"0x0\b|\[rip\+0x0\]", lambda m: rel if m.group() == "0x0" else f"[rip+{rel}]", t)
        t = re.sub(r"\s+#.*$", "", t)                          # objdump's own comments (# 29e <readline+0x1e>)
        t = re.sub(r"\s+", " ", t).replace(" ,", ",")
        if re.match(r"(nop|xchg ax,ax|data16|cs nop|fs nop)", t):      # alignment padding is not the compiler's decision about the program
            continue
        out.append("    " + t)
    return out


def count(func, build, obj=None):
    return sum(1 for l in body(func, build, obj) if not l.endswith(":"))


if __name__ == "__main__":
    a = sys.argv[1:]
    if a and a[0] == "--count":
        print(count(a[1], a[2]))
    elif a and a[0] == "--table":
        func = a[1]
        print(f"{'':8}" + "".join(f"{o:>5}" for o in OPTS))
        for cc in ("gcc", "clang"):
            print(f"{cc:8}" + "".join(f"{count(func, cc + '-' + o):>5}" for o in OPTS))
    else:
        for b in a[1:]:
            if len(a) > 2:
                print(f"--- {b}")
            print("\n".join(body(a[0], b)))
