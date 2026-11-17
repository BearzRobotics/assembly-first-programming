#!/usr/bin/env python3
"""pe_info.py - read a PE/COFF image (EXE or DLL) the way the Windows loader and a debugger do, using only the standard library.

  pe_info.py FILE                 headers, sections, data directories, imports, exports, debug directory
  pe_info.py --headers FILE       only the headers
  pe_info.py --sections FILE
  pe_info.py --imports FILE       imports (and delay-load imports), one line per function
  pe_info.py --exports FILE
  pe_info.py --debug FILE         the debug directory, and the symbol-server key of the PDB
  pe_info.py --json FILE          everything as JSON (used by the checkers and by Chapters 19 and 20)

It follows the Microsoft "PE Format" document (learn.microsoft.com/windows/win32/debug/pe-format). It reads PE32+ (64-bit) files
and PE32 files, and refuses anything else with a message."""
import json
import struct
import sys

MACHINES = {0x14c: "x86 (i386)", 0x8664: "x64 (AMD64)", 0xaa64: "ARM64", 0x1c4: "ARM Thumb-2"}
SUBSYSTEMS = {1: "native", 2: "windows (GUI)", 3: "console", 9: "windows CE", 10: "EFI application", 14: "xbox"}
DLL_CHARS = [(0x0020, "HIGH_ENTROPY_VA"), (0x0040, "DYNAMIC_BASE"), (0x0080, "FORCE_INTEGRITY"), (0x0100, "NX_COMPAT"),
             (0x0200, "NO_ISOLATION"), (0x0400, "NO_SEH"), (0x0800, "NO_BIND"), (0x1000, "APPCONTAINER"),
             (0x2000, "WDM_DRIVER"), (0x4000, "GUARD_CF"), (0x8000, "TERMINAL_SERVER_AWARE")]
FILE_CHARS = [(0x0001, "RELOCS_STRIPPED"), (0x0002, "EXECUTABLE_IMAGE"), (0x0004, "LINE_NUMS_STRIPPED"),
              (0x0008, "LOCAL_SYMS_STRIPPED"), (0x0020, "LARGE_ADDRESS_AWARE"), (0x0100, "32BIT_MACHINE"),
              (0x0200, "DEBUG_STRIPPED"), (0x2000, "DLL")]
SECTION_CHARS = [(0x20, "code"), (0x40, "initialized"), (0x80, "uninitialized"), (0x02000000, "discardable"),
                 (0x10000000, "shared"), (0x20000000, "execute"), (0x40000000, "read"), (0x80000000, "write")]
DIRS = ["export", "import", "resource", "exception", "certificate", "base-reloc", "debug", "architecture", "global-ptr",
        "tls", "load-config", "bound-import", "iat", "delay-import", "clr-header", "reserved"]
DEBUG_TYPES = {0: "unknown", 1: "COFF", 2: "CodeView", 3: "FPO", 4: "MISC", 9: "BORLAND", 12: "VC_FEATURE", 13: "POGO",
               14: "ILTCG", 16: "REPRO", 19: "EX_DLLCHARACTERISTICS"}


class PE:
    def __init__(self, path):
        self.data = open(path, "rb").read()
        d = self.data
        if d[:2] != b"MZ":
            raise SystemExit(f"{path}: not a PE file (no MZ signature)")
        self.lfanew = struct.unpack_from("<I", d, 0x3c)[0]
        if d[self.lfanew:self.lfanew + 4] != b"PE\0\0":
            raise SystemExit(f"{path}: not a PE file (no PE signature at 0x{self.lfanew:x})")
        o = self.lfanew + 4
        (self.machine, self.nsec, self.timestamp, self.symptr, self.nsyms, self.optsize,
         self.characteristics) = struct.unpack_from("<HHIIIHH", d, o)
        o += 20
        self.opt = o
        self.magic = struct.unpack_from("<H", d, o)[0]
        if self.magic == 0x20b:
            self.pe32plus = True
            self.entry = struct.unpack_from("<I", d, o + 16)[0]
            self.imagebase = struct.unpack_from("<Q", d, o + 24)[0]
            fixed = o + 32
            tail = 24
        elif self.magic == 0x10b:
            self.pe32plus = False
            self.entry = struct.unpack_from("<I", d, o + 16)[0]
            self.imagebase = struct.unpack_from("<I", d, o + 28)[0]
            fixed = o + 32
            tail = 24
        else:
            raise SystemExit(f"{path}: optional header magic 0x{self.magic:x} is neither PE32 (0x10b) nor PE32+ (0x20b)")
        self.secalign, self.filealign = struct.unpack_from("<II", d, fixed)
        (self.major_os, self.minor_os) = struct.unpack_from("<HH", d, fixed + 8)
        self.imagesize, self.headersize, self.checksum, self.subsystem, self.dllchars = struct.unpack_from(
            "<IIIHH", d, fixed + 24)
        stack = fixed + 40
        w = 8 if self.pe32plus else 4
        self.stack_reserve, self.stack_commit, self.heap_reserve, self.heap_commit = struct.unpack_from(
            "<" + ("Q" if w == 8 else "I") * 4, d, stack)
        rest = stack + 4 * w
        self.ndirs = struct.unpack_from("<I", d, rest + 4)[0]
        self.dirs = []
        for i in range(min(self.ndirs, 16)):
            self.dirs.append(struct.unpack_from("<II", d, rest + 8 + 8 * i))
        self.strtab = self.symptr + 18 * self.nsyms if self.symptr else None
        so = self.opt + self.optsize
        self.sections = []
        for i in range(self.nsec):
            name, vsize, va, rawsize, rawptr, _r, _l, _n, _ln, chars = struct.unpack_from("<8sIIIIIIHHI", d, so + 40 * i)
            name = name.rstrip(b"\0").decode("latin-1")
            if name.startswith("/") and self.strtab and name[1:].isdigit():      # a long name lives in the COFF string table
                p = self.strtab + int(name[1:])
                name = d[p:d.index(b"\0", p)].decode("latin-1")
            self.sections.append(dict(name=name, vsize=vsize, va=va, rawsize=rawsize, rawptr=rawptr, chars=chars))

    def off(self, rva):
        for s in self.sections:
            if s["va"] <= rva < s["va"] + max(s["vsize"], s["rawsize"]):
                return rva - s["va"] + s["rawptr"]
        if rva < self.headersize:
            return rva
        raise ValueError(f"RVA 0x{rva:x} is in no section")

    def cstr(self, rva):
        o = self.off(rva)
        return self.data[o:self.data.index(b"\0", o)].decode("latin-1")

    def directory(self, name):
        i = DIRS.index(name)
        return self.dirs[i] if i < len(self.dirs) else (0, 0)

    def _thunks(self, rva):
        w = 8 if self.pe32plus else 4
        o = self.off(rva)
        out = []
        while True:
            v = struct.unpack_from("<Q" if w == 8 else "<I", self.data, o)[0]
            if v == 0:
                return out
            out.append(v)
            o += w

    def _names(self, rva):
        high = 1 << (63 if self.pe32plus else 31)
        res = []
        for v in self._thunks(rva):
            if v & high:
                res.append(f"#{v & 0xffff}")
            else:
                res.append(self.cstr((v & 0x7fffffff) + 2))
        return res

    def imports(self, delay=False):
        rva, size = self.directory("delay-import" if delay else "import")
        if not rva:
            return []
        o = self.off(rva)
        out = []
        while True:
            if delay:
                attrs, name, mod, iat, int_, *_ = struct.unpack_from("<IIIIIIII", self.data, o)
                if name == 0:
                    return out
                out.append((self.cstr(name), self._names(int_)))
                o += 32
            else:
                oft, _t, _f, name, ft = struct.unpack_from("<IIIII", self.data, o)
                if name == 0:
                    return out
                out.append((self.cstr(name), self._names(oft or ft)))
                o += 20

    def exports(self):
        rva, size = self.directory("export")
        if not rva:
            return None
        o = self.off(rva)
        _c, _t, _mj, _mn, name, base, nfunc, nnames, aof, aon, aoo = struct.unpack_from("<IIHHIIIIIII", self.data, o)
        names = []
        for i in range(nnames):
            nrva = struct.unpack_from("<I", self.data, self.off(aon) + 4 * i)[0]
            ordi = struct.unpack_from("<H", self.data, self.off(aoo) + 2 * i)[0]
            frva = struct.unpack_from("<I", self.data, self.off(aof) + 4 * ordi)[0]
            names.append((self.cstr(nrva), ordi + base, frva))
        return dict(dll=self.cstr(name), ordinal_base=base, functions=nfunc, names=names)

    def debug(self):
        rva, size = self.directory("debug")
        if not rva:
            return []
        out = []
        for i in range(size // 28):
            ch, ts, mj, mn, typ, sz, arva, aptr = struct.unpack_from("<IIHHIIII", self.data, self.off(rva) + 28 * i)
            e = dict(type=DEBUG_TYPES.get(typ, str(typ)), size=sz, raw_ptr=aptr)
            if typ == 2 and self.data[aptr:aptr + 4] == b"RSDS":
                g = self.data[aptr + 4:aptr + 20]
                d1, d2, d3 = struct.unpack("<IHH", g[:8])
                guid = f"{d1:08X}-{d2:04X}-{d3:04X}-{g[8:10].hex().upper()}-{g[10:16].hex().upper()}"
                age = struct.unpack_from("<I", self.data, aptr + 20)[0]
                path = self.data[aptr + 24:self.data.index(b"\0", aptr + 24)].decode("latin-1")
                e.update(guid=guid, age=age, pdb=path)
            out.append(e)
        return out

    def symbol_server_key(self):
        """The path a symbol server uses for the PDB of this image: NAME.pdb/GUIDAGE/NAME.pdb (GUID without dashes, age in hex)."""
        for e in self.debug():
            if "guid" in e:
                base = e["pdb"].replace("\\", "/").split("/")[-1]
                return f"{base}/{e['guid'].replace('-', '')}{e['age']:X}/{base}"
        return None

    def flags(self, value, table):
        return [n for bit, n in table if value & bit]

    def summary(self):
        return dict(
            machine=MACHINES.get(self.machine, hex(self.machine)), subsystem=SUBSYSTEMS.get(self.subsystem, str(self.subsystem)),
            format="PE32+" if self.pe32plus else "PE32", image_base=hex(self.imagebase), entry_rva=hex(self.entry),
            sections=len(self.sections), file_characteristics=self.flags(self.characteristics, FILE_CHARS),
            dll_characteristics=self.flags(self.dllchars, DLL_CHARS), dll_characteristics_value=hex(self.dllchars),
            is_dll=bool(self.characteristics & 0x2000), os_version=f"{self.major_os}.{self.minor_os}",
            timestamp=hex(self.timestamp), stack_reserve=self.stack_reserve, stack_commit=self.stack_commit)


def show_headers(p):
    s = p.summary()
    print(f"format           {s['format']}")
    print(f"machine          {s['machine']}")
    print(f"subsystem        {s['subsystem']}")
    print(f"image kind       {'DLL' if s['is_dll'] else 'EXE'}")
    print(f"image base       {s['image_base']}")
    print(f"entry point RVA  {s['entry_rva']}")
    print(f"file flags       {' '.join(s['file_characteristics'])}")
    print(f"DllCharacteristics 0x{p.dllchars:04x}  {' '.join(s['dll_characteristics']) or '(none)'}")
    print(f"sections         {s['sections']}")


def show_sections(p):
    print(f"{'name':<10} {'vsize':>8} {'rva':>8} {'rawsize':>8}  flags")
    for s in p.sections:
        print(f"{s['name']:<10} {s['vsize']:>8x} {s['va']:>8x} {s['rawsize']:>8x}  {' '.join(p.flags(s['chars'], SECTION_CHARS))}")


def show_dirs(p):
    for i, (rva, size) in enumerate(p.dirs):
        if rva or size:
            print(f"directory {DIRS[i]:<12} rva {rva:#x} size {size:#x}")


def show_imports(p):
    for delay in (False, True):
        for dll, names in p.imports(delay):
            for n in names:
                print(f"{'delay ' if delay else ''}{dll.lower()}  {n}")


def show_exports(p):
    e = p.exports()
    if not e:
        print("(no export directory)")
        return
    print(f"export directory of {e['dll']}: {len(e['names'])} named, ordinal base {e['ordinal_base']}")
    for n, o, r in e["names"]:
        print(f"  {o:>3}  {n}  rva {r:#x}")


def show_debug(p):
    ds = p.debug()
    if not ds:
        print("(no debug directory)")
    for e in ds:
        print(f"debug entry      {e['type']}")
        if "guid" in e:
            print(f"  PDB name       {e['pdb']}")
            print(f"  GUID           {e['guid']}")
            print(f"  age            {e['age']}")
    k = p.symbol_server_key()
    if k:
        print(f"symbol server    {k}")


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    mode, path = ("all", argv[-1]) if len(argv) == 2 else (argv[1], argv[2])
    p = PE(path)
    if mode == "--json":
        print(json.dumps(dict(summary=p.summary(), sections=p.sections, imports=p.imports(), delay_imports=p.imports(True),
                              exports=p.exports(), debug=p.debug(), symbol_server_key=p.symbol_server_key(),
                              directories={DIRS[i]: list(v) for i, v in enumerate(p.dirs) if v[0]}), indent=1))
    elif mode == "--headers": show_headers(p)
    elif mode == "--sections": show_sections(p)
    elif mode == "--imports": show_imports(p)
    elif mode == "--exports": show_exports(p)
    elif mode == "--debug": show_debug(p)
    elif mode == "--dirs": show_dirs(p)
    else:
        show_headers(p); print(); show_sections(p); print(); show_dirs(p); print(); show_imports(p); print(); show_debug(p)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
