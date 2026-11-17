#!/usr/bin/env python3
"""classdump.py FILE.class [--strings | --code METHOD]: read a Java class file by hand, following the Java Virtual Machine Specification chapter 4.
Prints the header, the number of constant-pool entries by kind and the methods with the size of their bytecode; with --strings, the Utf8 entries; with --code, the bytes of one method's bytecode.
(javap does all this and more; this is here to show that the format is simple enough to read with forty lines of Python.)"""
import struct, sys
from collections import Counter

data = open(sys.argv[1], "rb").read()
pos = 0


def u(fmt):
    global pos
    n = struct.calcsize(">" + fmt)
    v = struct.unpack_from(">" + fmt, data, pos)
    pos += n
    return v if len(v) > 1 else v[0]


magic = u("I")
minor, major = u("HH")
count = u("H")
KINDS = {1: "Utf8", 3: "Integer", 4: "Float", 5: "Long", 6: "Double", 7: "Class", 8: "String", 9: "Fieldref", 10: "Methodref", 11: "InterfaceMethodref",
         12: "NameAndType", 15: "MethodHandle", 16: "MethodType", 17: "Dynamic", 18: "InvokeDynamic", 19: "Module", 20: "Package"}
SIZES = {3: 4, 4: 4, 5: 8, 6: 8, 7: 2, 8: 2, 9: 4, 10: 4, 11: 4, 12: 4, 15: 3, 16: 2, 17: 4, 18: 4, 19: 2, 20: 2}
pool = {}
kinds = Counter()
i = 1
while i < count:
    tag = u("B")
    kinds[KINDS[tag]] += 1
    if tag == 1:
        n = u("H")
        pool[i] = data[pos:pos + n].decode("utf-8", "replace")
        pos += n
    else:
        pool[i] = data[pos:pos + SIZES[tag]]
        pos += SIZES[tag]
    i += 2 if tag in (5, 6) else 1
access, this_class, super_class = u("HHH")
ifaces = u("H")
pos += 2 * ifaces


def skip(n):
    global pos
    pos += n


def members():
    out = []
    for _ in range(u("H")):
        acc, name, desc, nattr = u("HHHH")
        code = None
        for _ in range(nattr):
            an, length = u("HI")
            if pool[an] == "Code":
                n = struct.unpack_from(">I", data, pos + 4)[0]
                code = data[pos + 8:pos + 8 + n]
            skip(length)
        out.append((pool[name], pool[desc], code))
    return out


fields = members()
methods = members()
if "--code" in sys.argv:
    want = sys.argv[sys.argv.index("--code") + 1]
    for n, d, c in methods:
        if n == want and c is not None:
            print(" ".join("%02x" % b for b in c))
elif "--strings" in sys.argv:
    for k, v in pool.items():
        if isinstance(v, str):
            print(k, repr(v))
else:
    print("magic %08x   version %d.%d   constant pool: %d entries" % (magic, major, minor, count - 1))
    print("pool kinds: " + ", ".join("%s %d" % kv for kv in sorted(kinds.items())))
    print("fields:  " + ", ".join("%s %s" % (n, d) for n, d, _ in fields))
    for n, d, c in methods:
        print("method   %-10s %-22s %s" % (n, d, ("%d bytes of bytecode" % len(c)) if c is not None else "no code"))
