#!/usr/bin/env python3
"""pedump.py - a small PE32+ (64-bit) reader written with `struct` only (Chapter 15).

    python3 pedump.py FILE dos | headers | sections | dirs | imports | exports | relocs | resources | version | rstrings | debug
    python3 pedump.py FILE rva 0x1310        (RVA -> section and file offset)

Field names are the ones in Microsoft's "PE Format" document (IMAGE_DOS_HEADER, IMAGE_FILE_HEADER,
IMAGE_OPTIONAL_HEADER64, IMAGE_SECTION_HEADER, IMAGE_IMPORT_DESCRIPTOR, IMAGE_EXPORT_DIRECTORY, ...).
Everything is read from the file the way the loader would read it: through RVAs and the section table.
"""
import struct
import sys

MACHINE = {0x8664: "AMD64", 0x14c: "I386", 0xaa64: "ARM64"}
SUBSYSTEM = {1: "NATIVE", 2: "WINDOWS_GUI", 3: "WINDOWS_CUI", 9: "WINDOWS_CE_GUI", 10: "EFI_APPLICATION"}
DIRS = ["EXPORT", "IMPORT", "RESOURCE", "EXCEPTION", "SECURITY", "BASERELOC", "DEBUG", "ARCHITECTURE", "GLOBALPTR", "TLS",
        "LOAD_CONFIG", "BOUND_IMPORT", "IAT", "DELAY_IMPORT", "COM_DESCRIPTOR", "RESERVED"]
CHARS = [(0x0001, "RELOCS_STRIPPED"), (0x0002, "EXECUTABLE_IMAGE"), (0x0004, "LINE_NUMS_STRIPPED"), (0x0008, "LOCAL_SYMS_STRIPPED"),
         (0x0020, "LARGE_ADDRESS_AWARE"), (0x2000, "DLL")]
DLLCHARS = [(0x0020, "HIGH_ENTROPY_VA"), (0x0040, "DYNAMIC_BASE"), (0x0080, "FORCE_INTEGRITY"), (0x0100, "NX_COMPAT"),
            (0x0200, "NO_ISOLATION"), (0x0400, "NO_SEH"), (0x0800, "NO_BIND"), (0x8000, "TERMINAL_SERVER_AWARE")]
SECCHARS = [(0x20, "CODE"), (0x40, "INITIALIZED_DATA"), (0x80, "UNINITIALIZED_DATA"), (0x02000000, "DISCARDABLE"),
            (0x20000000, "EXECUTE"), (0x40000000, "READ"), (0x80000000, "WRITE")]
RESTYPE = {1: "CURSOR", 2: "BITMAP", 3: "ICON", 4: "MENU", 5: "DIALOG", 6: "STRING", 9: "ACCELERATOR", 10: "RCDATA", 11: "MESSAGETABLE",
           14: "GROUP_ICON", 16: "VERSION", 24: "MANIFEST"}
DEBUGTYPE = {1: "COFF", 2: "CODEVIEW", 4: "MISC", 9: "BORLAND", 12: "VC_FEATURE", 13: "POGO", 16: "REPRO", 20: "EX_DLLCHARACTERISTICS"}


def names(value, table):
    return [n for bit, n in table if value & bit]


def cstr(b, off):
    return b[off:b.index(b"\0", off)].decode("latin-1")


class PE:
    def __init__(self, path):
        self.d = d = open(path, "rb").read()
        if d[:2] != b"MZ":
            raise SystemExit("no MZ signature")
        self.e_lfanew = struct.unpack_from("<I", d, 0x3c)[0]
        if d[self.e_lfanew:self.e_lfanew + 4] != b"PE\0\0":
            raise SystemExit("no PE signature")
        c = self.e_lfanew + 4
        (self.machine, self.nsections, self.timestamp, self.symtab, self.nsyms, self.optsize,
         self.characteristics) = struct.unpack_from("<HHIIIHH", d, c)
        o = c + 20
        self.opt = o
        self.magic = struct.unpack_from("<H", d, o)[0]
        if self.magic != 0x20b:
            raise SystemExit("only PE32+ (magic 0x20b) is handled")
        (self.entry, self.base_of_code, self.image_base, self.section_align, self.file_align) = struct.unpack_from("<IIQII", d, o + 16)
        (self.size_of_image, self.size_of_headers, self.checksum, self.subsystem, self.dllchars) = struct.unpack_from("<IIIHH", d, o + 56)
        self.stack_reserve, self.stack_commit, self.heap_reserve, self.heap_commit = struct.unpack_from("<QQQQ", d, o + 72)
        self.ndirs = struct.unpack_from("<I", d, o + 108)[0]
        self.dirs = [struct.unpack_from("<II", d, o + 112 + 8 * i) for i in range(self.ndirs)]
        sh = o + self.optsize
        strtab = self.symtab + self.nsyms * 18 if self.symtab else 0
        self.sections = []
        for i in range(self.nsections):
            raw = d[sh + 40 * i: sh + 40 * i + 40]
            name = raw[:8].rstrip(b"\0").decode("latin-1")
            if name.startswith("/") and strtab:
                name = cstr(d, strtab + int(name[1:]))      # a long name lives in the COFF string table
            vsize, va, rsize, rptr, _, _, _, _, ch = struct.unpack_from("<IIIIIIHHI", raw, 8)
            self.sections.append(dict(name=name, vsize=vsize, va=va, rsize=rsize, rptr=rptr, ch=ch))

    def section_of(self, rva):
        for s in self.sections:
            if s["va"] <= rva < s["va"] + max(s["vsize"], s["rsize"]):
                return s
        return None

    def off(self, rva):
        """RVA -> file offset: offset = rva - section.VirtualAddress + section.PointerToRawData."""
        if rva < self.size_of_headers:
            return rva
        s = self.section_of(rva)
        if s is None or rva - s["va"] >= s["rsize"]:
            raise ValueError(f"RVA {rva:#x} is not in the file")
        return rva - s["va"] + s["rptr"]

    def u16(self, rva): return struct.unpack_from("<H", self.d, self.off(rva))[0]
    def u32(self, rva): return struct.unpack_from("<I", self.d, self.off(rva))[0]
    def u64(self, rva): return struct.unpack_from("<Q", self.d, self.off(rva))[0]
    def str(self, rva): return cstr(self.d, self.off(rva))

    # ---- imports
    def imports(self):
        rva, size = self.dirs[1]
        out = []
        if not rva:
            return out
        i = 0
        while True:
            oft, ts, fwd, name, ft = struct.unpack_from("<IIIII", self.d, self.off(rva + 20 * i))
            if not (oft or name or ft):
                break
            funcs = []
            j = 0
            while True:
                t = self.u64((oft or ft) + 8 * j)
                if t == 0:
                    break
                if t >> 63:
                    funcs.append(("ordinal", t & 0xffff))
                else:
                    funcs.append((self.u16(t & 0x7fffffff), self.str((t & 0x7fffffff) + 2)))     # (hint, name)
                j += 1
            out.append(dict(dll=self.str(name), ilt=oft, iat=ft, funcs=funcs))
            i += 1
        return out

    # ---- exports
    def exports(self):
        rva, size = self.dirs[0]
        if not rva:
            return None
        (_, ts, _, _, name, base, nfunc, nnames, aof, aon, aoo) = struct.unpack_from("<IIHHIIIIIII", self.d, self.off(rva))
        names = {}
        for i in range(nnames):
            names[self.u16(aoo + 2 * i)] = self.str(self.u32(aon + 4 * i))
        funcs = []
        for i in range(nfunc):
            f = self.u32(aof + 4 * i)
            if f == 0:
                continue
            fwd = self.str(f) if rva <= f < rva + size else None
            funcs.append(dict(ordinal=base + i, rva=f, name=names.get(i), forwarder=fwd))
        return dict(dll=self.str(name), base=base, nfunc=nfunc, nnames=nnames, funcs=funcs)

    # ---- base relocations
    def relocs(self):
        rva, size = self.dirs[5]
        out = []
        pos = 0
        while rva and pos < size:
            page, blk = struct.unpack_from("<II", self.d, self.off(rva + pos))
            for k in range((blk - 8) // 2):
                e = self.u16(rva + pos + 8 + 2 * k)
                out.append((page + (e & 0xfff), e >> 12))
            pos += blk
        return out

    # ---- resources: a tree of directories; leaves are data entries
    def resources(self):
        rva, size = self.dirs[2]
        if not rva:
            return []
        leaves = []

        def walk(off, path):
            _, _, _, _, nn, ni = struct.unpack_from("<IIHHHH", self.d, self.off(rva + off))
            for i in range(nn + ni):
                nm, tgt = struct.unpack_from("<II", self.d, self.off(rva + off + 16 + 8 * i))
                if nm & 0x80000000:
                    n = self.off(rva + (nm & 0x7fffffff))
                    ln = struct.unpack_from("<H", self.d, n)[0]
                    key = self.d[n + 2:n + 2 + 2 * ln].decode("utf-16le")
                else:
                    key = nm
                if tgt & 0x80000000:
                    walk(tgt & 0x7fffffff, path + [key])
                else:
                    drva, dsize, cp, _ = struct.unpack_from("<IIII", self.d, self.off(rva + tgt))
                    leaves.append(dict(path=path + [key], rva=drva, size=dsize, data=self.d[self.off(drva):self.off(drva) + dsize]))

        walk(0, [])
        return leaves

    def debug(self):
        rva, size = self.dirs[6]
        out = []
        for i in range(size // 28 if rva else 0):
            _, ts, _, _, typ, dsize, arva, rptr = struct.unpack_from("<IIHHIIII", self.d, self.off(rva + 28 * i))
            e = dict(type=typ, size=dsize, rva=arva, ptr=rptr)
            if typ == 2 and self.d[rptr:rptr + 4] == b"RSDS":
                e["guid"] = self.d[rptr + 4:rptr + 20].hex()
                e["age"] = struct.unpack_from("<I", self.d, rptr + 20)[0]
                e["path"] = cstr(self.d, rptr + 24)
            out.append(e)
        return out


def version_strings(blob):
    """The StringFileInfo strings of a VS_VERSIONINFO resource: [(key, value)]."""
    out = []

    def node(off):
        length, vlen, typ = struct.unpack_from("<HHH", blob, off)
        p = off + 6
        e = p
        while blob[e:e + 2] != b"\0\0":
            e += 2
        key = blob[p:e].decode("utf-16le")
        p = (e + 2 + 3) & ~3
        return length, vlen, typ, key, p

    def walk(off, end, depth):
        while off + 6 <= end:
            length, vlen, typ, key, p = node(off)
            if length == 0:
                break
            if depth == 3 and typ == 1:                       # a String: the value is vlen UTF-16 characters
                out.append((key, blob[p:p + 2 * vlen].decode("utf-16le").rstrip("\0")))
            elif depth < 3:
                start = p + (vlen if depth == 0 else 0)       # the fixed file info (vlen bytes) precedes the children at depth 0
                walk((start + 3) & ~3, off + length, depth + 1)
            off = (off + length + 3) & ~3

    walk(0, len(blob), 0)
    return out


def string_table(blob):
    """An RT_STRING block: 16 strings, each a 16-bit length and that many UTF-16 characters."""
    out, p = [], 0
    for i in range(16):
        n = struct.unpack_from("<H", blob, p)[0]
        out.append(blob[p + 2:p + 2 + 2 * n].decode("utf-16le"))
        p += 2 + 2 * n
    return out


def main():
    p = PE(sys.argv[1])
    what = sys.argv[2]
    if what == "dos":
        print(f"e_magic MZ, e_lfanew {p.e_lfanew:#x}")
    elif what == "headers":
        print(f"Machine {MACHINE.get(p.machine, hex(p.machine))}  sections {p.nsections}  timestamp {p.timestamp:#x}  optional header {p.optsize} bytes")
        print("Characteristics " + " ".join(names(p.characteristics, CHARS)))
        print(f"entry RVA {p.entry:#x}  ImageBase {p.image_base:#x}  SectionAlignment {p.section_align:#x}  FileAlignment {p.file_align:#x}")
        print(f"SizeOfImage {p.size_of_image:#x}  SizeOfHeaders {p.size_of_headers:#x}  Subsystem {SUBSYSTEM.get(p.subsystem, p.subsystem)}")
        print("DllCharacteristics " + " ".join(names(p.dllchars, DLLCHARS)))
    elif what == "sections":
        for i, s in enumerate(p.sections):
            print(f"[{i:2}] {s['name']:<10} rva {s['va']:#08x}  vsize {s['vsize']:#07x}  raw {s['rptr']:#07x} +{s['rsize']:#07x}  {' '.join(names(s['ch'], SECCHARS))}")
    elif what == "dirs":
        for n, (rva, size) in zip(DIRS, p.dirs):
            if rva or size:
                print(f"{n:<14} rva {rva:#08x}  size {size:#06x}")
    elif what == "imports":
        for m in p.imports():
            print(f"{m['dll']}   (ILT {m['ilt']:#x}, IAT {m['iat']:#x})")
            for f in m["funcs"]:
                print(f"    ordinal {f[1]}" if f[0] == "ordinal" else f"    {f[1]}  (hint {f[0]})")
    elif what == "exports":
        e = p.exports()
        if e is None:
            print("no export directory")
            return
        print(f"{e['dll']}: ordinal base {e['base']}, {e['nfunc']} functions, {e['nnames']} names")
        for f in e["funcs"]:
            tail = f"forwarder -> {f['forwarder']}" if f["forwarder"] else f"rva {f['rva']:#x}"
            print(f"    ordinal {f['ordinal']:>2}  {f['name'] or '(no name)':<14} {tail}")
    elif what == "relocs":
        r = p.relocs()
        print(f"{len(r)} base relocations")
        for rva, typ in r:
            print(f"    {rva:#08x}  type {typ}")
    elif what == "resources":
        for r in p.resources():
            t = r["path"][0]
            print(f"{RESTYPE.get(t, t)}/{'/'.join(str(x) for x in r['path'][1:])}  rva {r['rva']:#x}  {r['size']} bytes")
    elif what == "version":
        for r in p.resources():
            if r["path"][0] == 16:
                for k, v in version_strings(r["data"]):
                    print(f"{k} = {v}")
    elif what == "rstrings":
        for r in p.resources():
            if r["path"][0] == 6:
                for i, t in enumerate(string_table(r["data"])):
                    if t:
                        print(f"string {(r['path'][1] - 1) * 16 + i}: {t}")
    elif what == "debug":
        for e in p.debug():
            print(f"{DEBUGTYPE.get(e['type'], e['type'])}  {e['size']} bytes" + (f"  {e['path']}" if "path" in e else ""))
    elif what == "rva":
        rva = int(sys.argv[3], 0)
        s = p.section_of(rva)
        print(f"RVA {rva:#x}: section {s['name'] if s else '(headers)'}, file offset {p.off(rva):#x}")


if __name__ == "__main__":
    main()
