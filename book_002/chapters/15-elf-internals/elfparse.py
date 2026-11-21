#!/usr/bin/env python3
"""elfparse.py - a small ELF64 little-endian reader, written with `struct` only (Chapter 15).

    python3 elfparse.py FILE header | phdrs | sections | dynamic | dynsym | relocs
    python3 elfparse.py kind FILE...      (one line per file: type, interpreter, dynamic section, PIE flag)

It reads exactly what the loader and the linker read: the file header, the program header table, the
section header table (if any) and the dynamic section. Every field name is the one in the ELF
specification and in <elf.h> / elf(5).
"""
import struct
import sys

PT = {0: "NULL", 1: "LOAD", 2: "DYNAMIC", 3: "INTERP", 4: "NOTE", 5: "SHLIB", 6: "PHDR", 7: "TLS",
      0x6474e550: "GNU_EH_FRAME", 0x6474e551: "GNU_STACK", 0x6474e552: "GNU_RELRO", 0x6474e553: "GNU_PROPERTY"}
ET = {0: "NONE", 1: "REL", 2: "EXEC", 3: "DYN", 4: "CORE"}
DT = {0: "NULL", 1: "NEEDED", 2: "PLTRELSZ", 3: "PLTGOT", 4: "HASH", 5: "STRTAB", 6: "SYMTAB", 7: "RELA", 8: "RELASZ",
      9: "RELAENT", 10: "STRSZ", 11: "SYMENT", 12: "INIT", 13: "FINI", 14: "SONAME", 15: "RPATH", 16: "SYMBOLIC",
      20: "PLTREL", 21: "DEBUG", 23: "JMPREL", 24: "BIND_NOW", 25: "INIT_ARRAY", 26: "FINI_ARRAY", 27: "INIT_ARRAYSZ",
      28: "FINI_ARRAYSZ", 29: "RUNPATH", 30: "FLAGS", 0x6ffffef5: "GNU_HASH", 0x6ffffff0: "VERSYM",
      0x6ffffff9: "RELACOUNT", 0x6ffffffb: "FLAGS_1", 0x6ffffffc: "VERDEF", 0x6ffffffd: "VERDEFNUM",
      0x6ffffffe: "VERNEED", 0x6fffffff: "VERNEEDNUM"}
SHT = {0: "NULL", 1: "PROGBITS", 2: "SYMTAB", 3: "STRTAB", 4: "RELA", 5: "HASH", 6: "DYNAMIC", 7: "NOTE", 8: "NOBITS",
       9: "REL", 11: "DYNSYM", 14: "INIT_ARRAY", 15: "FINI_ARRAY", 0x6ffffff6: "GNU_HASH",
       0x6ffffffd: "VERDEF", 0x6ffffffe: "VERNEED", 0x6fffffff: "VERSYM"}
BIND = {0: "LOCAL", 1: "GLOBAL", 2: "WEAK"}
TYPE = {0: "NOTYPE", 1: "OBJECT", 2: "FUNC", 3: "SECTION", 4: "FILE", 6: "TLS", 10: "IFUNC"}
RELOC = {1: "R_X86_64_64", 5: "R_X86_64_COPY", 6: "R_X86_64_GLOB_DAT", 7: "R_X86_64_JUMP_SLOT", 8: "R_X86_64_RELATIVE", 37: "R_X86_64_IRELATIVE"}


def cstr(blob, off):
    return blob[off:blob.index(b"\0", off)].decode()


class Elf:
    def __init__(self, path):
        self.d = open(path, "rb").read()
        d = self.d
        if d[:4] != b"\x7fELF" or d[4] != 2 or d[5] != 1:
            raise SystemExit("not a little-endian ELF64 file")
        (self.type, self.machine, _v, self.entry, self.phoff, self.shoff, self.flags, _eh, self.phentsize,
         self.phnum, self.shentsize, self.shnum, self.shstrndx) = struct.unpack_from("<HHIQQQIHHHHHH", d, 16)
        self.phdrs = [self._phdr(self.phoff + i * self.phentsize) for i in range(self.phnum)]
        self.sections = [self._shdr(self.shoff + i * self.shentsize) for i in range(self.shnum)] if self.shoff else []
        if self.sections:
            strtab = self.sections[self.shstrndx]
            for s in self.sections:
                s["name"] = cstr(d, strtab["offset"] + s["name_off"])

    def _phdr(self, off):
        t, f, o, va, pa, fs, ms, al = struct.unpack_from("<IIQQQQQQ", self.d, off)
        return dict(type=PT.get(t, hex(t)), flags=f, offset=o, vaddr=va, paddr=pa, filesz=fs, memsz=ms, align=al)

    def _shdr(self, off):
        n, t, f, a, o, sz, link, info, al, es = struct.unpack_from("<IIQQQQIIQQ", self.d, off)
        return dict(name_off=n, type=SHT.get(t, hex(t)), flags=f, addr=a, offset=o, size=sz, link=link, info=info,
                    align=al, entsize=es)

    # ---- the dynamic section, found through the PROGRAM header (the loader's way), not the section headers
    def va_to_off(self, va):
        for p in self.phdrs:
            if p["type"] == "LOAD" and p["vaddr"] <= va < p["vaddr"] + p["filesz"]:
                return va - p["vaddr"] + p["offset"]
        raise ValueError(hex(va))

    def dynamic(self):
        for p in self.phdrs:
            if p["type"] == "DYNAMIC":
                out = []
                for off in range(p["offset"], p["offset"] + p["filesz"], 16):
                    tag, val = struct.unpack_from("<qQ", self.d, off)
                    out.append((tag, val))
                    if tag == 0:
                        break
                return out
        return []

    def dyn_value(self, tag):
        return [v for t, v in self.dynamic() if t == tag]

    def dynstr(self, off):
        return cstr(self.d, self.va_to_off(self.dyn_value(5)[0]) + off)

    def dynsyms(self):
        """The dynamic symbol table. Its length is not stored in the dynamic section: take it from the
        section header if there is one, otherwise from the distance to the string table (they are adjacent)."""
        symtab = self.va_to_off(self.dyn_value(6)[0])
        strtab = self.va_to_off(self.dyn_value(5)[0])
        n = (strtab - symtab) // 24
        out = []
        for i in range(n):
            name, info, other, shndx, value, size = struct.unpack_from("<IBBHQQ", self.d, symtab + 24 * i)
            out.append(dict(num=i, value=value, size=size, type=TYPE.get(info & 15, str(info & 15)),
                            bind=BIND.get(info >> 4, str(info >> 4)), vis=["DEFAULT", "INTERNAL", "HIDDEN", "PROTECTED"][other & 3],
                            shndx=shndx, name=self.dynstr(name)))
        return out

    def relocs(self):
        out = []
        syms = self.dynsyms()
        for tab, size in ((7, 8), (23, 2)):
            if not self.dyn_value(tab):
                continue
            base = self.va_to_off(self.dyn_value(tab)[0])
            n = self.dyn_value(size)[0] // 24
            for i in range(n):
                off, info, add = struct.unpack_from("<QQq", self.d, base + 24 * i)
                t, s = info & 0xffffffff, info >> 32
                out.append(dict(offset=off, type=RELOC.get(t, str(t)), sym=syms[s]["name"] if s else "", addend=add,
                                table=".rela.dyn" if tab == 7 else ".rela.plt"))
        return out


def flags(f):
    return ("R" if f & 4 else " ") + ("W" if f & 2 else " ") + ("E" if f & 1 else " ")


def kind(path):
    e = Elf(path)
    flags1 = e.dyn_value(0x6ffffffb)
    pie = bool(flags1 and flags1[0] & 0x08000000)
    return (f"{ET.get(e.type, e.type):<4} interp={'yes' if any(p['type'] == 'INTERP' for p in e.phdrs) else 'no ':<3} "
            f"dynamic={'yes' if e.dynamic() else 'no ':<3} DF_1_PIE={'yes' if pie else 'no'}")


def main():
    if sys.argv[1] == "kind":
        for path in sys.argv[2:]:
            print(f"{path.split('/')[-1]:<18} {kind(path)}")
        return
    e = Elf(sys.argv[1])
    what = sys.argv[2]
    if what == "header":
        print(f"type {ET.get(e.type, e.type)}  machine {e.machine:#x}  entry {e.entry:#x}")
        print(f"program headers: {e.phnum} at {e.phoff}, {e.phentsize} bytes each")
        print(f"section headers: {e.shnum} at {e.shoff}, {e.shentsize} bytes each; names in section {e.shstrndx}")
    elif what == "phdrs":
        for p in e.phdrs:
            print(f"{p['type']:<14} off {p['offset']:#07x}  va {p['vaddr']:#07x}  filesz {p['filesz']:#07x}  memsz {p['memsz']:#07x}  {flags(p['flags'])}")
    elif what == "sections":
        for i, s in enumerate(e.sections):
            print(f"[{i:2}] {s['name']:<20} {s['type']:<10} addr {s['addr']:#07x}  off {s['offset']:#07x}  size {s['size']:#06x}")
    elif what == "dynamic":
        for tag, val in e.dynamic():
            name = DT.get(tag, hex(tag))
            if name in ("NEEDED", "SONAME", "RUNPATH", "RPATH"):
                print(f"{name:<12} {e.dynstr(val)}")
            else:
                print(f"{name:<12} {val:#x}")
    elif what == "dynsym":
        for s in e.dynsyms():
            print(f"{s['num']:2} {s['value']:#07x} {s['size']:3} {s['type']:<6} {s['bind']:<6} {s['vis']:<7} {s['shndx']:>5} {s['name']}")
    elif what == "relocs":
        for r in e.relocs():
            print(f"{r['offset']:#07x}  {r['type']:<20} {r['sym']:<28} {r['addend']:+#x}")


if __name__ == "__main__":
    main()
