#!/usr/bin/env python3
"""sigguess.py - guess a function's prototype from its machine code, the way you do it by eye.

    python3 sigguess.py PROGRAM ADDRESS[:SIZE] ...     guess the prototype of the function at each address

The rules are the System V AMD64 calling convention read backwards:
  * an argument register (rdi rsi rdx rcx r8 r9, or xmm0-xmm7 for floating point) that the function READS before it
    WRITES it must have been passed; the highest one read tells how many arguments there are (an argument the function never
    uses cannot be seen: the guess is a lower bound);
  * a read of [rsp + 8], [rsp + 16] ... before the function moves rsp is an argument passed on the stack (the seventh, ...);
  * the width the register is read at says how wide the argument is (edi: 32 bits, rdi: 64), a register used inside [...] is
    an address (a pointer), dil or sil is a byte;
  * what the function leaves in rax (eax, al) or xmm0 just before `ret` is its result; nothing, and it is void.
The scan goes straight down the instructions in address order, which is a simplification: a branch can make a register look
read-before-written. The script prints its evidence, so that you can overrule it.

The result is the hard part, and the callee alone cannot settle it: `fill` uses eax as a scratch register and returns nothing,
`first_upper` returns a char through one path of several. The CALLERS settle it: they either read al/eax/rax/xmm0 after the call
or they do not. The script reports both."""
import re, subprocess, sys

ARG_INT = ["rdi", "rsi", "rdx", "rcx", "r8", "r9"]
CALLER_SAVED = {"rax", "rcx", "rdx", "rsi", "rdi", "r8", "r9", "r10", "r11"}


def family(reg):
    reg = reg.lower()
    m = re.fullmatch(r"(?:r|e)?([abcd])x|([abcd])[lh]", reg)
    if m:
        return "r" + (m.group(1) or m.group(2)) + "x"
    m = re.fullmatch(r"(?:r|e)?(si|di|bp|sp)l?|(si|di|bp|sp)l", reg)
    if m:
        return "r" + (m.group(1) or m.group(2))
    m = re.fullmatch(r"r(\d+)[dwb]?", reg)
    if m:
        return "r" + m.group(1)
    if re.fullmatch(r"xmm\d+", reg):
        return reg
    return None


def width(reg):
    reg = reg.lower()
    if reg.startswith("xmm"):
        return "xmm"
    if re.fullmatch(r"r(\d+|[abcd]x|si|di|bp|sp)", reg):
        return 64
    if re.fullmatch(r"e[abcd]x|e(si|di|bp|sp)|r\d+d", reg):
        return 32
    if re.fullmatch(r"[abcd]x|(si|di|bp|sp)|r\d+w", reg):
        return 16
    return 8


REG = r"\b(?:r(?:[abcd]x|si|di|bp|sp|\d+[dwb]?)|e(?:[abcd]x|si|di|bp|sp)|[abcd][xlh]|(?:si|di|bp|sp)l?|xmm\d+)\b"


def split_ops(rest):
    rest = rest.split("#")[0].strip()
    ops, depth, cur = [], 0, ""
    for ch in rest:
        if ch == "[":
            depth += 1
        elif ch == "]":
            depth -= 1
        if ch == "," and depth == 0:
            ops.append(cur.strip()); cur = ""
        else:
            cur += ch
    if cur.strip():
        ops.append(cur.strip())
    return ops


def analyse(path, start, size=None):
    cmd = ["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={start:#x}"]
    cmd.append(f"--stop-address={start + size:#x}" if size else f"--stop-address={start + 0x400:#x}")
    out = subprocess.run(cmd + [path], capture_output=True, text=True).stdout
    insns = []
    for line in out.splitlines():
        m = re.match(r"\s*([0-9a-f]+):\t(\S+)\s*(.*)", line)
        if m:
            insns.append((int(m.group(1), 16), m.group(2), split_ops(m.group(3))))
    written, first_read = set(), {}          # register family -> how it was first read (register name as written, or "addr")
    stack_args, moved_rsp = set(), False
    last_ret_write = None
    ret_seen = False
    ret_kinds = set()                         # what the instructions just before each ret leave behind
    for k, (addr, op, ops) in enumerate(insns):
        reads, writes = [], []
        mem_regs = []
        for o in ops:
            for r in re.findall(REG, o):
                if "[" in o:
                    mem_regs.append(r)
        if op in ("push",):
            reads += ops; moved_rsp = True
        elif op in ("pop",):
            writes += ops
        elif op in ("call",):
            reads += mem_regs
            reads += [r for o in ops if "[" not in o for r in re.findall(REG, o)]
            # a call clobbers every caller-saved register and leaves its result in rax / xmm0
            for c in CALLER_SAVED:
                written.add(c)
            for i in range(16):
                written.add(f"xmm{i}")
            last_ret_write = ("rax", 64)
            continue
        elif op in ("ret", "jmp", "nop", "endbr64", "cltq", "cdqe", "cqto", "cltd", "leave") or op.startswith("j") or op.startswith("nop") or op == "data16":
            if op == "ret":
                ret_seen = True
                j = k - 1                                  # the last instruction before ret that is not part of the epilogue
                while j >= 0 and (insns[j][1] in ("pop", "leave", "nop") or insns[j][1].startswith("nop")
                                  or (insns[j][1] in ("add",) and insns[j][2][:1] == ["rsp"])):
                    j -= 1
                if j >= 0:
                    _, pop_, pops_ = insns[j]
                    if pop_ == "call":
                        ret_kinds.add("call")
                    elif pops_ and re.fullmatch(REG, pops_[0]) and family(pops_[0]) in ("rax", "xmm0") and pop_ not in ("cmp", "test", "push", "ucomisd"):
                        ret_kinds.add((family(pops_[0]), width(pops_[0])))
            if op == "jmp" and ops and (ops[0].startswith("[") or re.fullmatch(REG, ops[0])):
                ret_kinds.add("tail")
            if op == "jmp" and ops and "[" not in ops[0] and not re.search(REG, ops[0]):
                pass
            reads += [r for o in ops for r in re.findall(REG, o)]
            if op in ("cltq", "cdqe"):
                reads.append("eax"); writes.append("rax")
        elif op in ("cmp", "test", "ucomisd", "ucomiss", "comisd", "comiss"):
            reads += [r for o in ops for r in re.findall(REG, o)]
        elif op in ("xor", "sub", "pxor", "xorps", "xorpd") and len(ops) == 2 and ops[0] == ops[1]:
            writes.append(ops[0])
        elif op.startswith("set"):
            writes.append(ops[0])
        elif op.startswith("cmov"):
            reads += [r for o in ops for r in re.findall(REG, o)]
            writes.append(ops[0])
        elif op == "lea" and len(ops) == 2:
            wdest = width(re.findall(REG, ops[0])[0])
            for r in re.findall(REG, ops[1]):
                if family(r) and family(r) not in written and family(r) not in first_read:
                    first_read[family(r)] = {32: "e" + r[1:] if r.startswith("r") and r[1:].isalpha() else r, 64: r}.get(wdest, r)
            writes.append(ops[0])
        elif op in ("mov", "movzx", "movsx", "movsxd", "movss", "movsd", "movq", "movd", "movaps", "movapd", "movups", "movupd", "movdqa", "movdqu", "cvtsi2sd", "cvtsi2ss", "cvttsd2si", "cvtss2sd", "cvtsd2ss", "movabs") and len(ops) >= 2:
            dst, srcs = ops[0], ops[1:]
            if "[" in dst:
                reads += mem_regs
                reads += [r for o in srcs for r in re.findall(REG, o) if "[" not in o]
            else:
                reads += [r for o in srcs for r in re.findall(REG, o)]
                writes.append(dst)
        elif len(ops) >= 1:
            # two-operand arithmetic (add, imul, shl, addsd, mulsd, and, or ...): the destination is read and written
            for o in ops:
                reads += re.findall(REG, o)
            if "[" not in ops[0]:
                writes.append(ops[0])
            if op in ("mul", "div", "idiv", "imul") and len(ops) == 1:
                writes += ["rax", "rdx"]
        # stack arguments: [rsp + N], N >= 8, before rsp was moved
        for o in ops:
            m = re.search(r"\[rsp\+0x([0-9a-f]+)\]", o)
            if m and not moved_rsp and int(m.group(1), 16) >= 8 and op != "lea":
                stack_args.add(int(m.group(1), 16))
        if op in ("sub", "add") and ops and ops[0] == "rsp":
            moved_rsp = True
        for r in reads:
            f = family(r)
            if f and f not in written and f not in first_read:
                first_read[f] = ("addr" if r in mem_regs else r)
        for w in writes:
            f = family(w)
            if f:
                written.add(f)
                if f in ("rax",) or f == "xmm0":
                    last_ret_write = (f, width(w))
    # arguments
    int_used = [i for i, r in enumerate(ARG_INT) if r in first_read]
    n_int = (max(int_used) + 1) if int_used else 0
    xmm_used = [i for i in range(8) if f"xmm{i}" in first_read]
    args = []
    for i in range(n_int):
        r = ARG_INT[i]
        how = first_read.get(r)
        if how is None:
            args.append("?  (never read: unused or reached only by a branch)")
        elif how == "addr":
            args.append("pointer")
        else:
            w = width(how)
            args.append({8: "byte (char or bool)", 16: "16-bit", 32: "32-bit integer", 64: "64-bit integer or pointer"}[w])
    for i in xmm_used:
        args.append("floating point (xmm%d)" % i)
    for off in sorted(stack_args):
        args.append(f"on the stack at [rsp+{off:#x}]")
    kinds = [k for k in ret_kinds if isinstance(k, tuple)]
    if any(k[0] == "xmm0" for k in kinds):
        ret = "floating point (xmm0)"
    elif kinds:
        w = max(k[1] for k in kinds)
        ret = {8: "a byte (char or bool)", 16: "16-bit", 32: "a 32-bit integer (narrower if its callers only use al)", 64: "a 64-bit integer or pointer"}[w]
    elif "call" in ret_kinds or "tail" in ret_kinds:
        ret = "whatever the function it calls returns (a call or tail call ends it)"
    else:
        ret = "void (nothing is left in rax or xmm0 before ret)"
    return args, ret


_text = {}


def all_instructions(path):
    """Every instruction of .text, as (address, mnemonic, operands); read once."""
    if path not in _text:
        out = subprocess.run(["objdump", "-d", "-j", ".text", "-M", "intel", "--no-show-raw-insn", path], capture_output=True, text=True).stdout
        ins = []
        for line in out.splitlines():
            m = re.match(r"\s*([0-9a-f]+):\t(\S+)\s*(.*)", line)
            if m:
                ins.append((int(m.group(1), 16), m.group(2), split_ops(m.group(3))))
        _text[path] = ins
    return _text[path]


def caller_evidence(path, addr):
    """What the CALLERS do with the result: for every direct call to addr, the first thing read from rax/xmm0 afterwards.
    Returns (readers, calls): a dict like {'eax': 3} of what the first read was, and the number of direct call sites."""
    ins = all_instructions(path)
    seen = {}
    target = f"{addr:x}"
    calls = 0
    for k, (a, op, ops) in enumerate(ins):
        if op != "call" or not ops or ops[0].split()[0] != target:
            continue
        calls += 1
        for _, op2, ops2 in ins[k + 1:k + 14]:
            if op2.startswith("j") or op2 in ("ret", "call"):
                if op2 == "call":
                    pass
                break
            regs = [r for o in ops2 for r in re.findall(REG, o)]
            dst = ops2[0] if ops2 else ""
            src_regs = [r for o in (ops2[1:] if op2 in ("mov", "movzx", "movsx", "movsxd", "lea") else ops2) for r in re.findall(REG, o)]
            hit = [r for r in src_regs if family(r) in ("rax", "xmm0")]
            if hit:
                seen[hit[0]] = seen.get(hit[0], 0) + 1
                break
            if op2 in ("xor", "sub", "pxor") and ops2[0] == ops2[1] and family(ops2[0]) in ("rax", "xmm0"):
                break
            if family(dst) in ("rax", "xmm0") and op2 in ("mov", "movzx", "movsx", "movsxd", "lea", "movss", "movsd"):
                break
    return seen, calls


def describe(path, addr, size=None, callers=False):
    args, ret = analyse(path, addr, size)
    text = f"{addr:#x}: {len(args)} argument(s): " + (", ".join(args) if args else "none") + f"; returns {ret}"
    if callers:
        ev, calls = caller_evidence(path, addr)
        text += f"; of {calls} direct call(s), " + (", ".join(f"{n} read {r}" for r, n in sorted(ev.items())) if ev else "none read a result")
    return text


if __name__ == "__main__":
    prog = sys.argv[1]
    for a in sys.argv[2:]:
        addr, _, size = a.partition(":")
        print(describe(prog, int(addr, 0), int(size, 0) if size else None, callers=True))
