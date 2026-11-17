#!/usr/bin/env python3
"""ptrtable.py - read tables of pointers out of a stripped, position-independent program.

    python3 ptrtable.py find STRING              the data slot that points at the string STRING (a name field of a table)
    python3 ptrtable.py dump ADDRESS SLOTS       print SLOTS 8-byte slots at file address ADDRESS, resolving pointers
    python3 ptrtable.py callers OFFSET           every indirect call of the form  call [reg + OFFSET]  and the function it sits in

Why a script: in a PIE file the pointers stored in data are NOT in the data. The slot holds 0 (or a stale value) and the
dynamic loader fixes it at start-up using a relocation entry, R_X86_64_RELATIVE, whose ADDEND is the real value. Ghidra applies
the relocations for you; with readelf, objdump or a hex editor you must do it yourself, which is what this does.
The symbol build is used only to put names on addresses."""
import os, re, struct, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "09-following-data-through-a-program"))
import curlkey

path = curlkey.STRIPPED
blob = open(path, "rb").read()
sections = []
for l in subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout.splitlines():
    m = re.search(r"\]\s+(\.\S+)\s+\S+\s+([0-9a-f]+)\s+([0-9a-f]+)\s+([0-9a-f]+)", l)
    if m:
        sections.append((m.group(1), int(m.group(2), 16), int(m.group(3), 16), int(m.group(4), 16)))
reloc = {}
for l in subprocess.run(["readelf", "-rW", path], capture_output=True, text=True).stdout.splitlines():
    p = l.split()
    if len(p) >= 4 and p[2] == "R_X86_64_RELATIVE":
        reloc[int(p[0], 16)] = int(p[3], 16)


def section_of(addr):
    for name, va, off, size in sections:
        if va <= addr < va + size:
            return name
    return None


def read(addr, n):
    for name, va, off, size in sections:
        if va <= addr < va + size and name != ".bss":
            return blob[off + addr - va: off + addr - va + n]
    return b"\0" * n


def cstr(addr):
    b = read(addr, 64)
    return b[:b.index(b"\0")].decode(errors="replace") if b"\0" in b else None


def slot(addr):
    """The value the program sees in the 8-byte slot at addr after the loader has run."""
    return reloc.get(addr, struct.unpack("<Q", read(addr, 8))[0])


def describe(value):
    sec = section_of(value)
    if sec == ".text":
        f = curlkey.func_at(value)
        return f"{value:#x}  text: {f[0]}" + (f" + {f[2]:#x}" if f and f[2] else "") if f else f"{value:#x}  text"
    if sec in (".rodata",):
        s = cstr(value)
        return f"{value:#x}  .rodata: {s!r}"
    if sec:
        names = [n for a, s, n in curlkey.data_symbols() if a <= value < a + max(s, 1)]
        return f"{value:#x}  {sec}" + (f": {names[0]}" if names else "")
    return f"{value:#x}"


cmd = sys.argv[1]
if cmd == "find":
    want = sys.argv[2]
    # string tails are shared in .rodata ("file" can be the end of a longer string), so ask every pointer what text it points at
    hits = [(a, v) for a, v in sorted(reloc.items()) if section_of(v) == ".rodata" and cstr(v) == want]
    addrs = sorted({v for _, v in hits})
    print(f"the string {want!r} is at {', '.join(hex(x) for x in addrs)}; data slots that point at it:")
    for a, v in hits:
        nxt = slot(a + 8)
        print(f"  slot {a:#x} ({section_of(a)}); the next slot holds {describe(nxt) if nxt > 0xffff else nxt}")
elif cmd == "dump":
    base, n = int(sys.argv[2], 0), int(sys.argv[3])
    for i in range(n):
        a = base + 8 * i
        v = slot(a)
        print(f"  [{i:2}] +{8 * i:#04x}  {describe(v) if v > 0xffff else (v if v else 'NULL')}" if v else f"  [{i:2}] +{8 * i:#04x}  NULL")
elif cmd == "callers":
    off = int(sys.argv[2], 0)
    dis = subprocess.run(["objdump", "-d", "-j", ".text", "-M", "intel", "--no-show-raw-insn", path], capture_output=True, text=True).stdout
    sites = []
    for line in dis.splitlines():
        m = re.match(r"\s*([0-9a-f]+):\tcall\s+QWORD PTR \[(r\w+)\+0x([0-9a-f]+)\]", line)
        if m and int(m.group(3), 16) == off:
            f = curlkey.func_at(int(m.group(1), 16))
            sites.append((f[0] if f else "?", int(m.group(1), 16)))
    print(f"{len(sites)} call sites of the form  call [reg+{off:#x}]:")
    for n, a in sites:
        print(f"  {a:#x}  in {n}")
