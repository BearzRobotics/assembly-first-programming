#!/usr/bin/env python3
"""challenge_vm2.py - the solution of Chapter 27's independent challenge: the key of the stripped vm2.
1. find the bytecode and the handler table (vmtools.find); 2. classify each handler from its instructions (the features below are what reading them shows);
3. build the opcode map; 4. disassemble and solve (vmsolve). Prints the opcode map and the key."""
import os, re, subprocess, sys
CH = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "27-difficult-samples"))
sys.path.insert(0, CH)
import vmtools, vmsolve


def classify(path, addr):
    out = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={addr:#x}", f"--stop-address={addr + 0x80:#x}", path], capture_output=True, text=True).stdout
    body = []
    for l in out.splitlines():
        m = re.match(r"\s+[0-9a-f]+:\s+(.*)", l)
        if m:
            body.append(m.group(1))
            if body[-1] == "ret": break
    text = "\n".join(body)
    if "[rdi+0x14],0x1" in text and len(body) <= 4: return "end"
    if "[rdi+0x10],0x1" in text: return "eq"
    if "[rdi+0x38]" in text: return "loadin"
    if re.search(r"xor\s+DWORD PTR \[rdi", text): return "xori"
    if "and    r8d,0x7" in text or "and    esi,0x7" in text: return "roli"
    if re.search(r"add\s+dl,BYTE PTR", text): return "addi"
    return "?"


def run(path):
    table = vmtools.handler_table(path)
    names = {i: classify(path, va) for i, va, _ in table}
    opmap = ",".join(f"{i}={n}" for i, n in sorted(names.items()))
    return opmap, vmsolve.solve(path, opmap)


if __name__ == "__main__":
    opmap, key = run(os.path.join(CH, "out", "vm2"))
    print("opcode map:", opmap)
    print("key:", key)
