#!/usr/bin/env python3
# syscallinfo.py - answer "how do I call this system call from assembly?" from the documentation already on your machine.
#
#   python3 -I syscallinfo.py write
#
# It does by program what Appendix D section D.5 does by hand:
#   1. the NUMBER from the kernel header   /usr/include/x86_64-linux-gnu/asm/unistd_64.h   (#define __NR_write 1)
#   2. the C DECLARATION from the SYNOPSIS of   man 2 NAME
#   3. the ARGUMENT REGISTERS from the x86-64 row of   man 2 syscall :  rdi, rsi, rdx, r10, r8, r9
# and prints which register gets which parameter. Remember what it cannot tell you: the man page describes the C
# library WRAPPER, and the raw call returns -errno (Appendix D section D.4) where the wrapper returns -1.
import re, subprocess, sys

HEADER = "/usr/include/x86_64-linux-gnu/asm/unistd_64.h"
REGISTERS = ["rdi", "rsi", "rdx", "r10", "r8", "r9"]          # from the x86-64 row of the table in man 2 syscall

def number(name):
    for line in open(HEADER):
        m = re.fullmatch(r"#define __NR_(\w+) (\d+)\s*", line.rstrip())
        if m and m.group(1) == name:
            return int(m.group(2))
    return None

def synopsis(name):
    text = subprocess.run(["man", "2", name], capture_output=True, text=True,
                          env={"MANWIDTH": "200", "PATH": "/usr/bin:/bin", "LC_ALL": "C", "MANPAGER": "cat"}).stdout
    text = re.sub(r".\x08", "", text)                          # drop overstrike bold/underline
    m = re.search(r"\nSYNOPSIS\n(.*?)\nDESCRIPTION\n", text, re.S)
    if not m:
        return None
    body = " ".join(m.group(1).split())
    d = re.search(r"((?:[\w\s*]+?)\b" + re.escape(name) + r"\s*\(.*?\)\s*;)", body)
    return d.group(1).strip() if d else None

def parameters(declaration, name):
    inner = re.search(re.escape(name) + r"\s*\((.*)\)\s*;", declaration).group(1).strip()
    if ";" in inner:                       # modern pages: "write(size_t count; int fd, const void buf[count], size_t count)"
        inner = inner.split(";", 1)[1].strip()          # the part before ';' only declares a name used in an array bound
    if inner in ("", "void"):
        return []
    parts, depth, cur = [], 0, ""
    for c in inner:
        if c == "," and depth == 0:
            parts.append(cur.strip()); cur = ""
        else:
            depth += c in "([" ; depth -= c in ")]" ; cur += c
    parts.append(cur.strip())
    return parts

if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: syscallinfo.py NAME")
    name = sys.argv[1]
    n = number(name)
    if n is None:
        sys.exit(f"{name}: no __NR_{name} in {HEADER}: not a system call number on x86-64 (try: man -k {name})")
    print(f"{name}: system call number {n}   (mov eax, {n})")
    decl = synopsis(name)
    if not decl and synopsis("_" + name):  # exit is documented as _exit(2); the C function exit() is a different, library, one
        name = "_" + name
        decl = synopsis(name)
        print(f"  (documented as man 2 {name})")
    if not decl:
        print(f"  no declaration found in 'man 2 {name}' (the page may not exist: install manpages-dev)")
        sys.exit(0)
    print("  " + decl)
    params = parameters(decl, name)
    optional = [p for p in params if p.startswith("...")]
    params = [p for p in params if not p.startswith("...")]
    if optional:                           # open(path, flags, ... /* mode_t mode */): the raw call still has a third argument
        params.append(re.sub(r"^\.\.\.\s*/\*\s*(.*?)\s*\*/.*$", r"\1", optional[0]) + "   (optional in the C wrapper; the kernel reads the register)")
    for reg, p in zip(REGISTERS, params):
        print(f"  {reg:<4}= {p}")
    if len(params) > 6:
        print("  more than six parameters: the C wrapper packs them; see man 2 syscall")
