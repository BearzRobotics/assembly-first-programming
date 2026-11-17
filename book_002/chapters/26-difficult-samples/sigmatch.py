#!/usr/bin/env python3
"""sigmatch.py STRIPPED FUNCTIONS REFERENCE [MAPFILE] - name the library functions of a stripped static program by comparing their bytes with a reference
program built against the same library: the idea of Ghidra's Function ID and IDA's FLIRT, in 40 lines.

  STRIPPED    the stripped static program
  FUNCTIONS   Ghidra's list for it (address size name per line; `ghidra.sh STRIPPED functions`)
  REFERENCE   an UNSTRIPPED static program built from the same library (a different program is fine: only the library code is compared)
For each function (24 bytes or more) the instruction bytes are compared after the 4-byte operands of call/jmp (E8/E9) are zeroed (they point at other
functions, which are at different addresses in the two programs). Equal size and equal bytes: the name is copied. Prints a summary; MAPFILE gets 'address name'."""
import hashlib, re, subprocess, sys


def text_of(path):
    r = subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout
    m = re.search(r"\.text\s+PROGBITS\s+([0-9a-f]+)\s+([0-9a-f]+)\s+([0-9a-f]+)", r)
    va, off, size = (int(x, 16) for x in m.groups())
    return va, open(path, "rb").read()[off:off + size]


def mask(b):
    b = bytearray(b); i = 0
    while i < len(b) - 4:
        if b[i] in (0xE8, 0xE9): b[i + 1:i + 5] = bytes(4); i += 5
        else: i += 1
    return bytes(b)


def digest(va, text, addr, size):
    return hashlib.sha1(mask(text[addr - va:addr - va + size])).hexdigest()


stripped, flist, ref = sys.argv[1:4]
rva, rtext = text_of(ref)
sigs = {}          # first 24 masked bytes -> [(size, digest of the whole function, name)]
for line in subprocess.run(["nm", "-S", "--defined-only", ref], capture_output=True, text=True).stdout.splitlines():
    p = line.split()
    if len(p) == 4 and p[2] in "Tt" and int(p[1], 16) >= 24:
        a, n = int(p[0], 16), int(p[1], 16)
        sigs.setdefault(mask(rtext[a - rva:a - rva + 24]), []).append((n, digest(rva, rtext, a, n), p[3]))
sva, stext = text_of(stripped)
named, total, names = 0, 0, {}
for line in open(flist):
    a, size, name = line.split()
    a, size = int(a, 16), int(size)
    if size < 24 or not (sva <= a < sva + len(stext)): continue
    total += 1
    for n, h, nm in sigs.get(mask(stext[a - sva:a - sva + 24]), []):
        if digest(sva, stext, a, n) == h:      # same bytes over the reference function's whole length
            named += 1; names[a] = nm; break
print(f"{total} functions of 24 bytes or more; {named} named from the reference ({100 * named // total}%)")
if len(sys.argv) > 4:
    open(sys.argv[4], "w").write("".join(f"{a:08x} {n}\n" for a, n in sorted(names.items())))
