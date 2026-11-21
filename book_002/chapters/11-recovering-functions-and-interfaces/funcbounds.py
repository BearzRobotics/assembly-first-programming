#!/usr/bin/env python3
"""funcbounds.py - where do the functions of a stripped program begin? Five ways to find out, scored against the answer key.

    python3 funcbounds.py            the four reference-based methods
    python3 funcbounds.py --ghidra   and Ghidra's own automatic analysis of the stripped program (needs the chapter's project)

The program is the stripped curl of the case study; the answer key is `nm` on the symbol build, which has exactly the same code at
exactly the same addresses. Nothing here uses the key except to score the guesses."""
import os, re, struct, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "10-following-data-through-a-program"))
import curlkey

HERE = os.path.dirname(os.path.abspath(__file__))
path = curlkey.STRIPPED
key = {a: (n, s) for a, s, n in curlkey.text_symbols()}
text = None
for l in subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout.splitlines():
    m = re.search(r"\]\s+\.text\s+\S+\s+([0-9a-f]+)\s+[0-9a-f]+\s+([0-9a-f]+)", l)
    if m:
        text = (int(m.group(1), 16), int(m.group(1), 16) + int(m.group(2), 16))
TL, TH = text
keyt = {a for a in key if TL <= a < TH}

dis = subprocess.run(["objdump", "-d", "-j", ".text", "-M", "intel", "--no-show-raw-insn", path], capture_output=True, text=True).stdout
calls, leas, endbr, jmps = set(), set(), set(), []     # jmps: (address of a jmp or jcc, its target)
for line in dis.splitlines():
    m = re.match(r"\s*([0-9a-f]+):\t(\S+)\s*(.*)", line)
    if not m:
        continue
    a, op, rest = int(m.group(1), 16), m.group(2), m.group(3)
    if op == "endbr64":
        endbr.add(a)
    elif op == "call":
        t = re.match(r"(?:0x)?([0-9a-f]+)\b", rest)
        if t and not rest.startswith(("QWORD", "[")):
            calls.add(int(t.group(1), 16))
    elif op == "lea":
        t = re.search(r"# ([0-9a-f]+) ", rest + " ")
        if t:
            leas.add(int(t.group(1), 16))
    elif op == "jmp" or (op.startswith("j") and op != "jmp"):
        t = re.match(r"(?:0x)?([0-9a-f]+)\b", rest)
        if t and not rest.startswith(("QWORD", "[")):
            jmps.append((a, int(t.group(1), 16)))
relative = set()                                         # pointers stored in data: the addends of the R_X86_64_RELATIVE relocations
for l in subprocess.run(["readelf", "-rW", path], capture_output=True, text=True).stdout.splitlines():
    p = l.split()
    if len(p) >= 4 and p[2] == "R_X86_64_RELATIVE":
        relative.add(int(p[3], 16))


def inside(s):
    return {x for x in s if TL <= x < TH}


def score(name, found, indent=0):
    found = inside(found)
    tp = len(found & keyt)
    print(f"{name:42} found {len(found):5}  right {tp:5}  recall {100 * tp / len(keyt):5.1f}%  precision {100 * tp / max(1, len(found)):5.1f}%")
    return found


print(f"the answer key: {len(keyt)} function symbols in .text ({TL:#x}-{TH:#x})")
score("1. direct call targets", calls)
score("2. endbr64 (the CET marker at a function's start)", endbr)
a3 = score("3. addresses loaded with lea [rip+X]", leas)
score("4. pointers stored in data (relocations)", relative)
union = score("1 + 2 + 3 + 4", calls | endbr | leas | relative)
# clue 5: a jump that LEAVES the function it is in is a tail call (or a jump to a cold fragment): its target is a function start.
# "the function it is in" is what clues 1-4 already found: from one start up to the next.
import bisect
starts = sorted(inside(union))
tail = set()
for a, t in jmps:
    i = bisect.bisect_right(starts, a) - 1
    lo = starts[i] if i >= 0 else TL
    hi = starts[i + 1] if i + 1 < len(starts) else TH
    if TL <= t < TH and not (lo <= t < hi):
        tail.add(t)
score("5. jumps that leave their function", tail)
union = score("1 + 2 + 3 + 4 + 5", union | tail)
if "--ghidra" in sys.argv:
    out = subprocess.run([os.path.join(HERE, "gh.sh"), "run", "curl_stripped", "ReListFunctions"], capture_output=True, text=True).stdout
    g = set()
    for line in out.splitlines():
        m = re.match(r"([0-9a-f]+)\s+\d+\s+\S+", line)
        if m:
            g.add(int(m.group(1), 16) - curlkey.GHIDRA_BASE)
    score("Ghidra's automatic analysis", g)
missed = sorted(keyt - union)
print(f"missed by all five: {len(missed)}: " + ", ".join(sorted({'weak stubs of typecheck-gcc.h' if key[a][0].startswith('W') else key[a][0] for a in missed}) ) if len({key[a][0].startswith('W') for a in missed}) == 1 else f"missed by all five: {len(missed)}")
print("extra (not in the key): " + ", ".join(f"{x:#x}" for x in sorted(inside(union) - keyt)))
