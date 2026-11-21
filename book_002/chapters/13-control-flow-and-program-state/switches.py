#!/usr/bin/env python3
"""switches.py BINARY [MIN] - find the switch statements that the compiler turned into jump tables, from the machine code alone.

The pattern (x86-64, position-independent code, 4-byte relative entries):
      lea    rT,[rip+X]            # the table's address
      cmp    eax,N                 # the highest case number
      ja     default
      movsxd rax,DWORD PTR [rT+rax*4]
      add    rax,rT
      jmp    rax                   # (notrack jmp rax with CET)
so a switch with N+1 cases. Prints one line per switch with at least MIN cases (default 8): the address of the `cmp`, the table address,
and the number of cases. (Which function a switch is in is a different question: static functions have no `endbr64`, so look at the address in Ghidra.)
"""
import re, subprocess, sys

binary = sys.argv[1]
minimum = int(sys.argv[2]) if len(sys.argv) > 2 else 8
out = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", binary], capture_output=True, text=True, check=True).stdout
lines = []
for l in out.split("\n"):
    m = re.match(r"^\s*([0-9a-f]+):\t(\S+(?: \S+)?)\s*(.*)$", l)
    if m:
        lines.append((int(m.group(1), 16), m.group(2), m.group(3)))
last_lea = {}
func = 0
found = []
for i, (addr, op, arg) in enumerate(lines):
    if op == "endbr64":
        func = addr
    m = re.match(r"lea\s+(\w+),\[rip\+0x[0-9a-f]+\]\s+# ([0-9a-f]+)", f"{op} {arg}")
    if m:
        last_lea[m.group(1)] = int(m.group(2), 16)
    if op.endswith("jmp") or op == "jmp":
        pass
    if op in ("notrack jmp", "jmp") and arg.strip() in ("rax", "rdx", "rcx", "rsi", "rdi", "r8", "r9"):
        window = lines[max(0, i - 6):i]
        txt = [f"{o} {a}" for _, o, a in window]
        mov = next((t for t in txt if re.match(r"movsxd \w+,DWORD PTR \[(\w+)\+\w+\*4\]", t)), None)
        cmpn = next((re.match(r"cmp\s+\w+,(0x[0-9a-f]+)", t) for t in txt if re.match(r"cmp\s+\w+,0x[0-9a-f]+", t)), None)
        if mov and cmpn:
            reg = re.match(r"movsxd \w+,DWORD PTR \[(\w+)\+", mov).group(1)
            n = int(cmpn.group(1), 16) + 1
            if reg in last_lea and n >= minimum:
                cmp_addr = next(a for a, o, ar in window if o == "cmp" and ar.endswith(cmpn.group(1)))
                found.append((func, cmp_addr, last_lea[reg], n))
for func, cmp_addr, table, n in sorted(found, key=lambda x: x[1]):
    print(f"switch at {cmp_addr:#x}: {n:3d} cases, table at {table:#x}")
