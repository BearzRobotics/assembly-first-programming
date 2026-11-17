#!/usr/bin/env python3
"""dtb.py - list the devices of QEMU's "virt" machine: name, base address, size. No device-tree compiler needed.

QEMU can write the machine's description (a "flattened device tree", the format firmware hands to an operating system):
    qemu-system-riscv64 -machine virt,dumpdtb=virt.dtb -nographic -display none
This script reads that file and prints every node that has a `reg` property (base and size, 2 cells each on this machine).
Usage: python3 -I dtb.py [FILE.dtb]      (with no argument it asks QEMU for the description itself)"""
import struct, subprocess, sys, tempfile, os

def parse(blob):
    magic, total, off_struct, off_strings = struct.unpack(">IIII", blob[:16])
    assert magic == 0xD00DFEED, "not a device tree blob"
    pos, path, out = off_struct, [], []
    def cstr(b, p):
        e = b.index(b"\0", p); return b[p:e].decode(), e + 1
    while True:
        tok = struct.unpack(">I", blob[pos:pos + 4])[0]; pos += 4
        if tok == 1:                                   # FDT_BEGIN_NODE
            name, pos = cstr(blob, pos); pos = (pos + 3) & ~3
            path.append(name)
        elif tok == 2:                                 # FDT_END_NODE
            path.pop()
        elif tok == 3:                                 # FDT_PROP
            n, nameoff = struct.unpack(">II", blob[pos:pos + 8]); pos += 8
            val = blob[pos:pos + n]; pos = (pos + n + 3) & ~3
            pname, _ = cstr(blob, off_strings + nameoff)
            if pname == "reg" and n >= 16:
                base, size = struct.unpack(">QQ", val[:16])
                out.append(("/".join(path) or "/", base, size))
        elif tok == 4:                                 # FDT_NOP
            pass
        elif tok == 9:                                 # FDT_END
            return out

if __name__ == "__main__":
    if len(sys.argv) > 1:
        blob = open(sys.argv[1], "rb").read()
    else:
        with tempfile.TemporaryDirectory() as d:
            f = os.path.join(d, "virt.dtb")
            subprocess.run(["qemu-system-riscv64", "-machine", f"virt,dumpdtb={f}", "-nographic", "-display", "none"],
                           capture_output=True, timeout=30)
            blob = open(f, "rb").read()
    for name, base, size in sorted(parse(blob), key=lambda t: t[1]):
        leaf = name.split("/")[-1]
        if leaf.startswith("virtio_mmio"):
            continue                                   # eight identical virtio slots: leave them out
        print(f"{base:#012x}  {size:#10x}  {leaf}")
