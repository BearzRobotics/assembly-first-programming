#!/usr/bin/env python3
"""vmtools.py - helpers for taking apart the bytecode programs of vm.c (section 27.8).

  vmtools.py find BINARY                 where are the bytecode and the table of handlers?  (reads main's instructions: works on a stripped file)
  vmtools.py table BINARY                the handlers: opcode number -> address of its code (and its symbol, when the file has symbols)
  vmtools.py dis BINARY MAP              disassemble the bytecode; MAP says what each opcode number means, e.g. 0=loadin,1=xori,2=addi,3=eq,4=end

Every instruction of this machine is one opcode byte, followed by one operand byte except `end`."""
import re, subprocess, sys


def objdump(path, *args):
    return subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", *args, path], capture_output=True, text=True).stdout


def segments(path):
    out = subprocess.run(["readelf", "-lW", path], capture_output=True, text=True).stdout
    return [tuple(int(x, 16) for x in m.groups()) for m in re.finditer(r"LOAD\s+(0x[0-9a-f]+)\s+(0x[0-9a-f]+)\s+\S+\s+(0x[0-9a-f]+)", out)]   # offset, vaddr, filesz


def read_at(path, va, n):
    data = open(path, "rb").read()
    for off, v, size in segments(path):
        if v <= va < v + size:
            return data[off + va - v: off + va - v + n]
    raise SystemExit(f"address {va:#x} is not in the file")


def find(path):
    """The dispatch loop is `call QWORD PTR [rbx+rax*8]`; the two `lea ..., [rip+...] # ADDRESS` before it load the bytecode and the table."""
    text = objdump(path)
    lines = text.splitlines()
    for i, l in enumerate(lines):
        m = re.search(r"call\s+QWORD PTR \[(r\w+)\+rax\*8\]", l)
        if m:
            table_reg = m.group(1)
            addrs = {}
            for k in range(i - 1, max(i - 25, 0), -1):
                m2 = re.search(r"lea\s+(r\w+),\[rip\+0x[0-9a-f]+\]\s+# (?:0x)?([0-9a-f]+)", lines[k])
                if m2: addrs.setdefault(m2.group(1), int(m2.group(2), 16))
            handlers = addrs[table_reg]
            code = [a for r, a in addrs.items() if r != table_reg][0]
            return code, handlers
    raise SystemExit("no indirect dispatch found")


def handler_table(path):
    code, tab = find(path)
    segs = segments(path)
    syms = {int(a, 16): n for a, _, n in (l.split() for l in subprocess.run(["nm", path], capture_output=True, text=True).stdout.splitlines() if len(l.split()) == 3)}
    out, i = [], 0
    while True:
        va = int.from_bytes(read_at(path, tab + 8 * i, 8), "little")
        if not 0x400000 <= va < 0x500000 or va in (code, tab) or i > 32: break
        out.append((i, va, syms.get(va, "")))
        i += 1
    return out


def dis(path, opmap):
    code, _ = find(path)
    names = dict((int(k), v) for k, v in (p.split("=") for p in opmap.split(",")))
    data = read_at(path, code, 512)
    pc, lines = 0, []
    while pc < len(data):
        op = data[pc]; name = names.get(op, f"op{op}")
        if name == "end": lines.append(f"{pc:3d}  end"); break
        lines.append(f"{pc:3d}  {name:<7} {data[pc + 1]}"); pc += 2
    return lines


if __name__ == "__main__":
    cmd, path = sys.argv[1], sys.argv[2]
    if cmd == "find":
        c, t = find(path); print(f"bytecode at {c:#x}, handler table at {t:#x}")
    elif cmd == "table":
        for i, va, n in handler_table(path): print(f"opcode {i} -> {va:#x} {n}".rstrip())
    elif cmd == "dis":
        print("\n".join(dis(path, sys.argv[3])))
