#!/usr/bin/env python3
"""ex4-switch-experiment.py - Chapter 7, exercise 4: when does gcc -O2 stop using a table lookup for classify()?
Builds variants of classify (the six cases 0..5 and more) and says what the code is: a lookup table of constants, a jump table
(an indirect jmp), or a chain of comparisons. Prints one line per variant."""
import os, re, subprocess, sys, tempfile

CH = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "07-recognizing-compiler-output"))
sys.path.insert(0, CH)
import show

BASE = [(0, 10), (1, 20), (2, 30), (3, 45), (4, 5), (5, 99)]


def style(cases):
    body = "".join(f"    case {c}: return {v};\n" for c, v in cases)
    src = "int f(int c)\n{\n    switch (c) {\n" + body + "    default: return -1;\n    }\n}\n"
    with tempfile.TemporaryDirectory() as d:
        open(d + "/f.c", "w").write(src)
        subprocess.run(["gcc", "-O2", "-fno-pie", "-fcf-protection=none", "-fno-asynchronous-unwind-tables", "-c", "-o", d + "/f.o", d + "/f.c"], check=True)
        code = [l.strip() for l in show.body("f", "x", obj=d + "/f.o")]
    if any(re.match(r"jmp QWORD PTR \[", l) for l in code):
        return "jump table (indirect jmp)"
    if any(re.match(r"mov\w* eax,(DWORD|WORD|BYTE) PTR \[r\w+(\*\d)?\+\.rodata\]", l) for l in code):
        return "table lookup of constants"
    return f"{sum(1 for l in code if l.startswith('cmp'))} comparisons, no table"


VARIANTS = {
    "cases 0..5 (classify)": BASE,
    "plus case 8": BASE + [(8, 7)],
    "plus case 20": BASE + [(20, 7)],
    "plus case 50": BASE + [(50, 7)],
    "plus case 100": BASE + [(100, 7)],
    "plus case 1000": BASE + [(1000, 7)],
    "cases 0,10,20,30,40,50": [(i * 10, v) for i, (_, v) in enumerate(BASE)],
}

if __name__ == "__main__":
    for name, cases in VARIANTS.items():
        print(f"{name:26} {style(cases)}")
