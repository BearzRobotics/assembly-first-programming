#!/usr/bin/env python3
"""show.py OBJECT FUNCTION - the instructions of one function, Intel syntax, without addresses, bytes, trailing padding or comments;
a call to another function is written with its name (taken from the relocation)."""
import re
import subprocess
import sys

obj, fn = sys.argv[1], sys.argv[2]
out = subprocess.run(["llvm-objdump", "-d", "-r", "--x86-asm-syntax=intel", "--no-show-raw-insn", f"--disassemble-symbols={fn}", obj],
                     capture_output=True, text=True).stdout.splitlines()
start = next(i for i, l in enumerate(out) if re.match(rf"[0-9a-f]+ <{re.escape(fn)}>:", l))
body = []
for l in out[start + 1:]:
    if not l.strip():
        continue
    m = re.match(r"\s+[0-9a-f]+:\s+(IMAGE_REL_\w+|R_X86_64_\w+)\s+([\w.$@]+)", l)
    if m:
        body[-1] = re.sub(r"0x[0-9a-f]+ <[^>]*>", m.group(2), body[-1])
        continue
    body.append(re.sub(r"\s+#.*$", "", re.sub(r"^\s*[0-9a-f]+:\s+", "", l)))
while body and body[-1].strip() == "nop":
    body.pop()
print("\n".join(body))
