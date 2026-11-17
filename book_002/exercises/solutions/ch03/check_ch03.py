#!/usr/bin/env python3
"""check_ch03.py - re-derive the Chapter 3 solutions from the samples (run `make` in the chapter first)."""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "03-identifying-an-executable")
os.chdir(CH)
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, **k):
    r = subprocess.run(cmd, capture_output=True, text=True, **k)
    return r.stdout + r.stderr


ident = lambda p: run(sys.executable, "-I", "identify.py", p)

# ex1
o = ident("out/notes.txt")
check("PIE executable" in o and "x86-64" in o and "packed:    no" in o and "libc.so.6" in o, "ex1: notes.txt is a dynamically linked x86-64 PIE program")
# ex2
a, b = os.path.getsize("out/hello_pie"), os.path.getsize("out/hello_static")
check(b // a == 51, f"ex2: the static program is {b // a} times larger ({b} / {a} bytes)")
check("Number of program headers:         14" in run("readelf", "-h", "out/hello_pie") and "Number of program headers:         11" in run("readelf", "-h", "out/hello_static"),
      "ex2: 14 program headers (dynamic) against 11 (static)")
# ex3
check("shared library" in ident("out/mystery_a") and "dynamic, no interpreter" in ident("out/mystery_a"), "ex3: mystery_a is a shared library")
check("PIE executable" in ident("out/mystery_b") and "stripped (no .symtab)" in ident("out/mystery_b"), "ex3: mystery_b is a stripped PIE program")
check("PE32+ (executable)" in ident("out/mystery_c") and "kernel32.dll" in ident("out/mystery_c"), "ex3: mystery_c is a PE32+ program importing kernel32.dll")
# ex4
sol = os.path.join(HERE, "ex4-entry-and-sections.py")
o = run(sys.executable, "-I", sol, "out/hello_pie")
h = run("readelf", "-h", "out/hello_pie")
entry = re.search(r"Entry point address:\s+(0x[0-9a-f]+)", h).group(1)
nsec = re.search(r"Number of section headers:\s+(\d+)", h).group(1)
check(f"entry point: {entry}" in o and f"sections:    {nsec}" in o, f"ex4: the extended tool prints entry {entry} and {nsec} sections, as readelf does")
# ex5
d = open("out/hello_upx", "rb").read().replace(b"UPX!", b"XPU!")
open("out/_ex5", "wb").write(d)
check("not packed by UPX" in run("upx", "-t", "out/_ex5"), "ex5: upx -t says 'not packed by UPX'")
o = ident("out/_ex5")
check("maybe: the bytes look compressed or encrypted" in o and "none (no section header table)" in o, "ex5: identify.py falls back to 'maybe' and still reports no sections")
os.chmod("out/_ex5", 0o755)
check(run("out/_ex5").strip() == "hello", "ex5: the program with the changed marker still runs and prints hello")
os.remove("out/_ex5")
# challenge
o = ident("out/invoice.pdf")
check("ELF" in o and "UPX marker found" in o and "x86-64" in o, "challenge: invoice.pdf is a UPX-packed x86-64 ELF file")
r = subprocess.run(["upx", "-d", "-q", "-o", "out/_inv", "out/invoice.pdf"], capture_output=True, text=True)
check(r.returncode == 0 and os.path.getsize("out/_inv") == 816920, "challenge: the unpacked file is 816,920 bytes")
check(open("out/_inv", "rb").read() == open("out/challenge_plain", "rb").read(), "challenge: the unpacked file is the unpacked build, byte for byte")
s = run("strings", "out/_inv")
check("ledger-2026-q3" in s and "usage: tool KEY" in s and "access granted" in s, "challenge: strings finds the key, the usage line and the access message")
check("GCC: (Ubuntu 15.2.0" in run("readelf", "-p", ".comment", "out/_inv"), "challenge: .comment names GCC 15.2.0")
os.remove("out/_inv")
# documentation exercise
man = run("man", "5", "elf")
check("ELFCLASS64" in man and "ELFDATA2LSB" in man, "doc 1: man 5 elf defines ELFCLASS64 and ELFDATA2LSB")
h = open("out/notes.txt", "rb").read(8)
check(h[4] == 2 and h[5] == 1, "doc 1: class byte 2 (64-bit) and data byte 1 (little-endian)")
elf_h = open("/usr/include/elf.h").read()
check(re.search(r"#define EM_RISCV\s+243", elf_h) and re.search(r"#define\s+DF_1_PIE\s+0x08000000", elf_h), "doc 2: EM_RISCV is 243 and DF_1_PIE is 0x08000000")
check("RISC-V" in run("readelf", "-h", "out/tiny_riscv") and "Flags: NOW PIE" in run("readelf", "-d", "out/hello_pie"), "doc 2: readelf agrees")
o = ident("out/hello.exe")
check("Windows console" in o and "(executable)" in o, "doc 3: hello.exe is subsystem 3 (console) and not a DLL")
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
