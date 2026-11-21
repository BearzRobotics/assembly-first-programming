#!/usr/bin/env python3
"""ex6-survey.py DIR - for every ELF file in DIR: its kind (Chapter 15, section 15.8), NEEDED libraries, RUNPATH/RPATH, executable stack."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "15-elf-internals"))
import elfparse  # noqa: E402


def survey(path):
    with open(path, "rb") as f:
        if f.read(5) != b"\x7fELF\x02":
            return None
    e = elfparse.Elf(path)
    k = elfparse.kind(path)
    needed = [e.dynstr(v) for t, v in e.dynamic() if t == 1]
    rpath = [e.dynstr(v) for t, v in e.dynamic() if t in (15, 29)]
    stack = [p for p in e.phdrs if p["type"] == "GNU_STACK"]
    if e.type == 1:
        return f"{k} needed=- rpath=- execstack=n/a (an object file has no program headers)"
    execstack = "yes" if stack and stack[0]["flags"] & 1 else ("no" if stack else "unknown (no GNU_STACK: the loader assumes yes)")
    return f"{k} needed={','.join(needed) or '-'} rpath={','.join(rpath) or '-'} execstack={execstack}"


for name in sorted(os.listdir(sys.argv[1])):
    p = os.path.join(sys.argv[1], name)
    if os.path.isfile(p):
        s = survey(p)
        if s:
            print(f"{name:<22} {s}")
