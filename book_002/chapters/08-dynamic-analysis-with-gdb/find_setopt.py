#!/usr/bin/env python3
"""find_setopt.py BINARY OPTION... - which function was installed as the callback for each libcurl option?

libcurl's options are numbers fixed by its public header: CURLOPT_WRITEFUNCTION is 20011, CURLOPT_READFUNCTION 20012,
CURLOPT_XFERINFOFUNCTION 20219 (include/curl/curl.h; a documented constant is a signpost that survives stripping).
The curl tool does not call curl_easy_setopt directly: it calls its own helper, my_setopt(handle, "CURLOPT_NAME", OPTION, value), so
the option number is in edx and the value in rcx (the System V order rdi, rsi, rdx, rcx: Book 1, Appendix C), and a callback is installed by
    mov edx, 0x4e2b ... lea rcx, [rip + X] ... call my_setopt
This script finds each `mov edx, OPTION` in the disassembly of a PIE program and prints the address X loaded into rcx within the
next 8 instructions (or the 4 before it: the compiler may load rcx first): the address of the callback, in the file's own addresses.
"""
import re
import subprocess
import sys

OPTIONS = {"WRITEFUNCTION": 20011, "READFUNCTION": 20012, "XFERINFOFUNCTION": 20219}
binary = sys.argv[1]
text = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", binary], capture_output=True, text=True).stdout
ins = []
for line in text.splitlines():
    m = re.match(r"\s+([0-9a-f]+):\s+(\w+)\s*(.*)", line)
    if m:
        ins.append(m.groups())
for name in sys.argv[2:]:
    num = OPTIONS[name]
    for i, (addr, op, args) in enumerate(ins):
        if op == "mov" and re.fullmatch(rf"edx,0x{num:x}", args.strip()):
            for a2, op2, args2 in ins[max(0, i - 4):i] + ins[i + 1:i + 9]:
                m = re.match(r"rcx,\[rip\+[^\]]+\]\s+# ([0-9a-f]+)", args2) if op2 == "lea" else None
                if m:
                    print(f"CURLOPT_{name} ({num}): set at 0x{addr}, callback at 0x{m.group(1)}")
                    break
