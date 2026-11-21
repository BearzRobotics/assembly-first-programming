#!/usr/bin/env python3
"""cfg.py BINARY START STOP - the control-flow graph of one function, from the disassembly alone.

A basic block starts at the function's first instruction, at every jump target, and after every jump or return; it ends at a jump,
a return, or just before the next block. Direct jumps give the edges; `jmp rax`-style indirect jumps (switch tables) end a block with
"indirect". Output, one line per block:   BLOCK-START..LAST-INSTRUCTION  N insns  the-last-mnemonic  -> successors
and then   blocks B, edges E, decisions D, cyclomatic complexity D + 1   (the usual measure of how many independent paths there are;
D counts every extra way out of a block, so a block with two exits adds one).
"""
import re, subprocess, sys

binary, start, stop = sys.argv[1], int(sys.argv[2], 16), int(sys.argv[3], 16)
out = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={start:#x}", f"--stop-address={stop:#x}", binary],
                     capture_output=True, text=True, check=True).stdout
insns = []
for line in out.split("\n"):
    m = re.match(r"^\s*([0-9a-f]+):\t(\S+)\s*(.*)$", line)
    if m:
        insns.append((int(m.group(1), 16), m.group(2), re.sub(r"\s*<.*$|\s*#.*$", "", m.group(3)).strip()))
# alignment padding between functions and before loop heads is not code: drop it
insns = [x for x in insns if not (x[1].startswith(("nop", "data16", "cs", "ds")) or (x[1] == "xchg" and x[2] == "ax,ax"))]
addrs = [a for a, _, _ in insns]
JUMPS = {"jmp"} | {f"j{c}" for c in "a ae b be c e g ge l le na nae nb nbe nc ne ng nge nl nle no np ns nz o p pe po s z".split()}
leaders = {addrs[0]}
for i, (a, op, arg) in enumerate(insns):
    if op in JUMPS or op == "ret":
        if i + 1 < len(insns):
            leaders.add(addrs[i + 1])
        if op in JUMPS and re.fullmatch(r"[0-9a-f]+", arg):
            t = int(arg, 16)
            if start <= t < stop:
                leaders.add(t)
leaders = sorted(leaders)
blocks = []
for k, lead in enumerate(leaders):
    nxt = leaders[k + 1] if k + 1 < len(leaders) else stop
    body = [x for x in insns if lead <= x[0] < nxt]
    blocks.append(body)
edges = 0
decisions = 0
for body in blocks:
    a, op, arg = body[-1]
    succ = []
    if op == "ret":
        pass
    elif op in JUMPS:
        if re.fullmatch(r"[0-9a-f]+", arg):
            succ.append(f"{int(arg, 16):x}")
        else:
            succ.append("indirect")
        if op != "jmp":
            nxt = next((x[0] for blk in blocks for x in blk if x[0] > a), None)
            if nxt:
                succ.append(f"{nxt:x}")
    else:
        nxt = next((x[0] for blk in blocks for x in blk if x[0] > a), None)
        if nxt:
            succ.append(f"{nxt:x}")
    edges += len(succ)
    decisions += max(0, len(succ) - 1)
    print(f"{body[0][0]:x}..{a:x}  {len(body):2d} insns  {op:<5} -> {', '.join(succ) if succ else '(returns)'}")
print(f"blocks {len(blocks)}, edges {edges}, decisions {decisions}, cyclomatic complexity {decisions + 1}")
