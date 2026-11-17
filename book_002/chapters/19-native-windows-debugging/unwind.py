#!/usr/bin/env python3
"""unwind.py - decode the Windows x64 unwind data of a PE file: the .pdata table (RUNTIME_FUNCTION) and the UNWIND_INFO behind each entry,
including, for a function with a C-specific handler (__try/__except), the scope table in .xdata. Standard library plus pe_info.py.

  unwind.py FILE                  every function with unwind data
  unwind.py FILE NAME_OR_RVA      one function (a name from the COFF symbol table, or an RVA such as 0x1480)

Follows Microsoft's "x64 exception handling" documentation (learn.microsoft.com: Windows x64 exception handling / unwind data)."""
import os
import struct
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "18-building-a-windows-analysis-environment"))
from pe_info import PE  # noqa: E402

REGS = ["rax", "rcx", "rdx", "rbx", "rsp", "rbp", "rsi", "rdi"] + [f"r{i}" for i in range(8, 16)]
FLAGS = {1: "EHANDLER", 2: "UHANDLER", 4: "CHAININFO"}


def symbols(path, pe):
    """name by RVA, from llvm-nm (a stripped or lld-linked file has none)."""
    out = subprocess.run(["llvm-nm", "--defined-only", path], capture_output=True, text=True).stdout
    names = {}
    for line in out.splitlines():
        parts = line.split()
        if len(parts) == 3 and parts[1] in "Tt":
            names[int(parts[0], 16) - pe.imagebase] = parts[2]
    return names


def decode_codes(raw, count):
    """The unwind codes, in the order stored (last prologue operation first), as text."""
    codes, i = [], 0
    while i < count:
        off, b = raw[2 * i], raw[2 * i + 1]
        op, info = b & 15, b >> 4
        slot = lambda k: struct.unpack_from("<H", raw, 2 * (i + k))[0]
        if op == 0:
            codes.append((off, f"PUSH_NONVOL {REGS[info]}")); i += 1
        elif op == 1 and info == 0:
            codes.append((off, f"ALLOC_LARGE {slot(1) * 8}")); i += 2
        elif op == 1:
            codes.append((off, f"ALLOC_LARGE {slot(1) | (slot(2) << 16)}")); i += 3
        elif op == 2:
            codes.append((off, f"ALLOC_SMALL {info * 8 + 8}")); i += 1
        elif op == 3:
            codes.append((off, "SET_FPREG")); i += 1
        elif op == 4:
            codes.append((off, f"SAVE_NONVOL {REGS[info]} at rsp+{slot(1) * 8}")); i += 2
        elif op == 5:
            codes.append((off, f"SAVE_NONVOL_FAR {REGS[info]} at rsp+{slot(1) | (slot(2) << 16)}")); i += 3
        elif op == 8:
            codes.append((off, f"SAVE_XMM128 xmm{info} at rsp+{slot(1) * 16}")); i += 2
        elif op == 9:
            codes.append((off, f"SAVE_XMM128_FAR xmm{info} at rsp+{slot(1) | (slot(2) << 16)}")); i += 3
        elif op == 10:
            codes.append((off, f"PUSH_MACHFRAME {'with' if info else 'without'} error code")); i += 1
        else:
            codes.append((off, f"unknown op {op}")); i += 1
    return codes


def entries(pe):
    rva, size = pe.directory("exception")
    o = pe.off(rva) if rva else 0
    for i in range(size // 12):
        yield struct.unpack_from("<III", pe.data, o + 12 * i)


def info_at(pe, rva):
    o = pe.off(rva)
    d = pe.data
    vf, prolog, count, fr = d[o], d[o + 1], d[o + 2], d[o + 3]
    flags = vf >> 3
    raw = d[o + 4:o + 4 + 2 * count]
    end = o + 4 + 2 * ((count + 1) & ~1)
    res = dict(version=vf & 7, flags=[n for b, n in FLAGS.items() if flags & b], prolog=prolog, frame_reg=REGS[fr & 15] if fr & 15 else None,
               frame_off=(fr >> 4) * 16, codes=decode_codes(raw, count), handler=None, scope=[], chain=None)
    if flags & 3:
        res["handler"] = struct.unpack_from("<I", d, end)[0]
        # a C-specific handler's data: a count, then (begin, end, handler-or-filter, jump target) RVAs
        n = struct.unpack_from("<I", d, end + 4)[0]
        if 0 < n < 64:
            res["scope"] = [struct.unpack_from("<IIII", d, end + 8 + 16 * k) for k in range(n)]
    if flags & 4:
        res["chain"] = struct.unpack_from("<III", d, end)
    return res


def show(pe, names, begin, endr, uinfo):
    u = info_at(pe, uinfo)
    name = names.get(begin, "")
    print(f"function {name or '(no name)'}  rva {begin:#x}..{endr:#x}  size {endr - begin}")
    print(f"  unwind info: version {u['version']}  flags {' '.join(u['flags']) or '-'}  prolog size {u['prolog']}"
          f"  frame register {u['frame_reg'] or '-'}" + (f" offset {u['frame_off']:#x}" if u['frame_reg'] else ""))
    for off, text in u["codes"]:
        print(f"    at prolog offset {off}: {text}")
    if u["handler"] is not None:
        print(f"  handler rva {u['handler']:#x}" + (f" ({names[u['handler']]})" if u["handler"] in names else ""))
        for b, e, h, j in u["scope"]:
            print(f"  scope: try {b:#x}..{e:#x}  filter {h:#x}  except-block {j:#x}")


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    path = argv[1]
    pe = PE(path)
    names = symbols(path, pe)
    want = argv[2] if len(argv) > 2 else None
    found = False
    for begin, endr, uinfo in entries(pe):
        if want is not None:
            if want.startswith("0x") or want.isdigit():
                if int(want, 0) != begin:
                    continue
            elif names.get(begin) != want:
                continue
        show(pe, names, begin, endr, uinfo)
        found = True
    if not found:
        print("no such function with unwind data")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
