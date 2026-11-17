#!/usr/bin/env python3
"""check_identify.py - run identify.py on every sample of Chapter 3 and check what it says (and what the standard tools say).

Each sample has a list of phrases its report must contain. The tests compare identify.py with `file` and readelf too, so a mistake in
the chapter's own tool is caught by a second opinion.
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True).stdout


EXPECT = {
    "out/hello_pie": ["ELF, 64-bit, little-endian", "x86-64", "PIE executable", "interpreter /lib64/ld-linux-x86-64.so.2", "needs libc.so.6",
                      "not stripped", "GCC: (Ubuntu", "build-id:  present (20 bytes)", "packed:    no"],
    "out/hello_nopie": ["executable (fixed address)", "dynamic", "not stripped"],
    "out/hello_stripped": ["PIE executable", "stripped (no .symtab)", "GCC: (Ubuntu"],
    "out/hello_static": ["static (no interpreter, no dynamic section)", "not stripped", "packed:    no"],
    "out/libgreet.so": ["shared library", "dynamic, no interpreter"],
    "out/hello_upx": ["none (no section header table)", "packed:    yes (UPX marker found)"],
    "out/hello.exe": ["PE32+ (executable)", "x86-64", "Windows console", ".text, .rdata, .idata", "kernel32.dll", "native (no CLR header)"],
    "out/Hello.class": ["Java class file, version 65.0 (Java 21)", "managed (JVM bytecode)"],
    "out/macho_header.bin": ["Mach-O 64-bit, little-endian, x86-64, executable"],
    "out/tiny_riscv": ["64-bit, little-endian", "RISC-V", "static"],
    "out/tiny_avr": ["32-bit, little-endian", "AVR", "static"],
    "out/notes.txt": ["ELF, 64-bit", "PIE executable"],
    "out/script.sh": ["script, interpreter line: /bin/sh"],
    "out/noise.bin": ["unknown (no known magic number)", "maybe: the bytes look compressed or encrypted"],
    "out/invoice.pdf": ["ELF", "UPX marker found", "none (no section header table)"],
    "out/mystery_a": ["shared library"],
    "out/mystery_b": ["PIE executable", "stripped"],
    "out/mystery_c": ["PE32+"],
}
for path, phrases in EXPECT.items():
    if not os.path.exists(path):
        check(False, f"{path} exists (run make)")
        continue
    out = run(sys.executable, "-I", "identify.py", path)
    missing = [p for p in phrases if p not in out]
    check(not missing, f"identify.py {path}: " + ("report has all of " + str(len(phrases)) + " expected phrases" if not missing else f"missing {missing}\n{out}"))

# a second opinion from file(1)
FILE = {"out/hello_pie": "pie executable", "out/hello_nopie": "ELF 64-bit LSB executable", "out/hello_stripped": "stripped",
        "out/hello_static": "statically linked", "out/libgreet.so": "shared object", "out/hello_upx": "no section header",
        "out/hello.exe": "PE32+ executable", "out/Hello.class": "compiled Java class data, version 65.0",
        "out/macho_header.bin": "Mach-O 64-bit x86_64 executable", "out/tiny_riscv": "RISC-V", "out/tiny_avr": "Atmel AVR",
        "out/notes.txt": "pie executable", "out/noise.bin": "data"}
for path, phrase in FILE.items():
    check(phrase in run("file", "-b", path), f"file -b {path} says '{phrase}'")

# entropy: unpacked program well below 7, packed and random above
ent = {p: float(run(sys.executable, "-I", "identify.py", "--entropy", p)) for p in ("out/hello_pie", "out/hello_static", "out/hello_upx", "out/noise.bin")}
check(ent["out/hello_pie"] < 4 and ent["out/hello_static"] < 6.5 and ent["out/hello_upx"] > 7.5 and ent["out/noise.bin"] > 7.9,
      f"entropy: plain programs {ent['out/hello_pie']}/{ent['out/hello_static']}, packed {ent['out/hello_upx']}, random {ent['out/noise.bin']}")

# UPX round trip, and a broken marker
r = subprocess.run(["upx", "-d", "-q", "-o", "out/_unpacked", "out/hello_upx"], capture_output=True, text=True)
check(r.returncode == 0 and open("out/_unpacked", "rb").read() == open("out/hello_static", "rb").read(), "upx -d restores hello_static byte for byte")
d = open("out/hello_upx", "rb").read().replace(b"UPX!", b"XPU!")
open("out/_broken", "wb").write(d)
r = subprocess.run(["upx", "-t", "out/_broken"], capture_output=True, text=True)
check("not packed by UPX" in r.stdout + r.stderr, "with the UPX! marker changed, upx refuses: 'not packed by UPX'")
for f in ("out/_unpacked", "out/_broken"):
    os.remove(f)

# the section/segment facts identify.py derives, against readelf
d = run("readelf", "-d", "out/hello_pie")
check("Flags: NOW PIE" in d and "Shared library: [libc.so.6]" in d, "readelf -d agrees: DF_1_PIE and NEEDED libc.so.6")
check("no symbols" in subprocess.run(["nm", "out/hello_stripped"], capture_output=True, text=True).stderr, "nm: the stripped program has no symbols")
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
