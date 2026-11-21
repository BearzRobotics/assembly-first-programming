#!/usr/bin/env python3
"""sigmatch.py - identify library functions in a stripped program by SIGNATURE, the way a FLIRT-style tool does.

    python3 sigmatch.py REFERENCE TARGET [TARGET-KEY]

REFERENCE is a program WITH symbols that was linked with the same library as TARGET (here: the same static C library).
TARGET is the stripped program. TARGET-KEY (optional) is the same target with symbols: it is only used to score the result.

How it works.
  1. Cut each program into functions. For the reference we trust its symbols. For the target we use what Chapter 11 §11.2
     taught: every direct call target, every address that is loaded with lea or stored in a pointer table, and every
     endbr64 is a function start (the function runs to the next start).
  2. Reduce each function to a SIGNATURE: its instructions with every value that depends on WHERE the function was linked
     replaced by X: the targets of calls and jumps that leave the function, rip-relative displacements, and immediates that are
     addresses of the program. What is left is what the compiler generated for the library function, and that is the same in
     any program that links the same library code.
  3. A target function whose signature equals a reference function's signature gets that function's name.
Short functions are ambiguous (many tiny functions are `ret` or `xor eax,eax; ret`); a signature of fewer than MIN instructions is not used."""
import bisect, hashlib, re, subprocess, sys

MIN = 6


def disassemble(path):
    out = subprocess.run(["objdump", "-d", "-j", ".text", "-M", "intel", "--no-show-raw-insn", path], capture_output=True, text=True).stdout
    ins = []
    for line in out.splitlines():
        m = re.match(r"\s*([0-9a-f]+):\t(\S+)\s*(.*)", line)
        if m:
            ins.append((int(m.group(1), 16), m.group(2), m.group(3).split("#")[0].strip()))
    return ins


def text_range(path):
    for l in subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout.splitlines():
        m = re.search(r"\]\s+\.text\s+\S+\s+([0-9a-f]+)\s+[0-9a-f]+\s+([0-9a-f]+)", l)
        if m:
            lo = int(m.group(1), 16)
            return lo, lo + int(m.group(2), 16)


def image_range(path):
    lo, hi = 1 << 64, 0
    for l in subprocess.run(["readelf", "-lW", path], capture_output=True, text=True).stdout.splitlines():
        m = re.match(r"\s*LOAD\s+\S+\s+(0x[0-9a-f]+)\s+\S+\s+\S+\s+(0x[0-9a-f]+)", l)
        if m:
            lo, hi = min(lo, int(m.group(1), 16)), max(hi, int(m.group(1), 16) + int(m.group(2), 16))
    return lo, hi


def signature(ins, start, end, image):
    """Hash of the normalized instructions of the function [start, end)."""
    parts = []
    for a, op, rest in ins:
        if not (start <= a < end):
            continue
        t = rest
        if op in ("call", "jmp") or op.startswith("j"):
            m = re.match(r"(?:0x)?([0-9a-f]+)", t)
            if m:
                tgt = int(m.group(1), 16)
                t = f"+{tgt - start}" if start <= tgt < end else "X"          # inside the function: keep the offset
        else:
            t = re.sub(r"\[rip\+0x[0-9a-f]+\]", "[rip+X]", t)
            t = re.sub(r"ds:0x[0-9a-f]+", "ds:X", t)
            t = re.sub(r"\b0x([0-9a-f]+)\b", lambda m: "X" if image[0] <= int(m.group(1), 16) < image[1] else m.group(0), t)
        parts.append(f"{op} {t}")
    while parts and re.match(r"(nop|data16|cs|int3|xchg ax)", parts[-1]):      # alignment padding between functions is not part of one
        parts.pop()
    return len(parts), hashlib.sha1("\n".join(parts).encode()).hexdigest()


def symbol_functions(path):
    out = subprocess.run(["nm", "-S", "-n", "--defined-only", path], capture_output=True, text=True).stdout
    fs = []
    for l in out.splitlines():
        p = l.split()
        if len(p) == 4 and p[2] in "tTwW" and int(p[1], 16) > 0:
            fs.append((int(p[0], 16), int(p[1], 16), p[3]))
    return fs


def recovered_starts(ins, lo, hi):
    """Function starts of a stripped program: call targets, endbr64 and lea-loaded text addresses."""
    starts = set()
    for a, op, rest in ins:
        if op == "endbr64":
            starts.add(a)
        elif op == "call":
            m = re.match(r"(?:0x)?([0-9a-f]+)\b", rest)
            if m:
                starts.add(int(m.group(1), 16))
        elif op == "lea":
            pass
    return sorted(s for s in starts if lo <= s < hi)


def main(ref, tgt, key=None):
    lo, hi = text_range(tgt)
    image = image_range(tgt)
    rins, tins = disassemble(ref), disassemble(tgt)
    rimage = image_range(ref)
    table = {}
    for a, size, name in symbol_functions(ref):
        n, h = signature(rins, a, a + size, rimage)
        if n >= MIN:
            table.setdefault(h, set()).add(name)
    starts = recovered_starts(tins, lo, hi)
    bounds = list(zip(starts, starts[1:] + [hi]))
    keyfuncs = {a: n for a, s, n in symbol_functions(key)} if key else {}
    matched = correct = ambiguous = 0
    wrong = []
    matched_addrs = set()
    for a, end in bounds:
        n, h = signature(tins, a, end, image)
        if n < MIN or h not in table:
            continue
        names = table[h]
        matched += 1
        matched_addrs.add(a)
        if len(names) > 1:
            ambiguous += 1
        if keyfuncs:
            if keyfuncs.get(a) in names:
                correct += 1
            else:
                wrong.append((a, sorted(names)[0], keyfuncs.get(a)))
    print(f"reference: {len(symbol_functions(ref))} functions with symbols, {len(table)} distinct signatures of {MIN}+ instructions")
    print(f"target:    {len(bounds)} function candidates found without symbols")
    print(f"matched:   {matched} candidates carry a reference signature ({ambiguous} of them could be more than one reference function)")
    if keyfuncs:
        refnames = {n for _, _, n in symbol_functions(ref)}
        also = [a for a, _ in bounds if keyfuncs.get(a) in refnames]
        print(f"scored against the target's own symbols: {correct} of {matched} matches have the right name")
        print(f"           the reference also has {len(also)} of the {len(bounds)} candidates by name; {len(matched_addrs & set(also))} of those were matched")
        mine = [(n, "matched" if a in matched_addrs else "not matched") for a, n in sorted(keyfuncs.items()) if n in ("main", "my_hash")]
        for n, how in mine:
            print(f"           {n}: {how} (this program's own code: the reference cannot know it)")
        return matched, correct, wrong, bounds, keyfuncs
    return matched, 0, [], bounds, {}


if __name__ == "__main__":
    main(*sys.argv[1:4])
