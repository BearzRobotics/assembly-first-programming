#!/usr/bin/env python3
"""pe.py - a small PE reader written for Chapter 22 (standard library only).
   pe.py headers   FILE     machine, subsystem, image base, entry point, sections
   pe.py imports   FILE     the import table: each DLL and the functions taken from it
   pe.py exports   FILE     the export table
   pe.py resources FILE     the resource tree: type / name / language, size
   pe.py strings   FILE     the string-table resource (RT_STRING = 6), decoded
   pe.py menu      FILE [ID]  the MENU resource (classic format): every item with its command ID
   pe.py raw       FILE TYPE ID  the bytes of one resource, written to standard output (TYPE is the number, 10 = RCDATA)
   pe.py wide      FILE     UTF-16 strings of 4 or more characters found anywhere in the file
It reads the structures of the Microsoft PE format specification and nothing else; every number it prints can be compared with
llvm-readobj (the chapter's exercises do)."""
import struct, sys

RT = {1: "CURSOR", 2: "BITMAP", 3: "ICON", 4: "MENU", 5: "DIALOG", 6: "STRING", 8: "FONT", 9: "ACCELERATOR", 10: "RCDATA",
      11: "MESSAGETABLE", 12: "GROUP_CURSOR", 14: "GROUP_ICON", 16: "VERSION", 24: "MANIFEST"}


class PE:
    def __init__(self, path):
        self.d = open(path, "rb").read()
        d = self.d
        if d[:2] != b"MZ":
            raise SystemExit(f"{path}: not a PE file (no MZ)")
        self.pe = struct.unpack_from("<I", d, 0x3C)[0]
        if d[self.pe:self.pe + 4] != b"PE\0\0":
            raise SystemExit(f"{path}: no PE signature")
        (self.machine, self.nsec, _t, _s, _n, self.optsize, self.chars) = struct.unpack_from("<HHIIIHH", d, self.pe + 4)
        self.opt = self.pe + 24
        self.magic = struct.unpack_from("<H", d, self.opt)[0]
        self.is64 = self.magic == 0x20B
        (self.entry,) = struct.unpack_from("<I", d, self.opt + 16)
        if self.is64:
            (self.base,) = struct.unpack_from("<Q", d, self.opt + 24)
            dd = self.opt + 112
            self.subsystem = struct.unpack_from("<H", d, self.opt + 68)[0]
        else:
            (self.base,) = struct.unpack_from("<I", d, self.opt + 28)
            dd = self.opt + 96
            self.subsystem = struct.unpack_from("<H", d, self.opt + 68)[0]
        self.ndd = struct.unpack_from("<I", d, dd - 4)[0]
        self.dirs = [struct.unpack_from("<II", d, dd + 8 * i) for i in range(self.ndd)]
        sec = self.opt + self.optsize
        self.sections = []
        for i in range(self.nsec):
            name, vsize, va, rsize, raw = struct.unpack_from("<8sIIII", d, sec + 40 * i)
            self.sections.append((name.rstrip(b"\0").decode("latin1"), va, vsize, raw, rsize))

    def off(self, rva):
        for _n, va, vs, raw, rs in self.sections:
            if va <= rva < va + max(vs, rs):
                return raw + rva - va
        raise ValueError(f"rva {rva:#x} is in no section")

    def cstr(self, rva):
        o = self.off(rva)
        return self.d[o:self.d.index(b"\0", o)].decode("latin1")

    def imports(self):
        rva, size = self.dirs[1]
        out = []
        if not rva:
            return out
        o = self.off(rva)
        step = 8 if self.is64 else 4
        while True:
            oft, _t, _f, name, iat = struct.unpack_from("<IIIII", self.d, o)
            if name == 0:
                break
            funcs = []
            p = self.off(oft or iat)
            while True:
                (v,) = struct.unpack_from("<Q" if self.is64 else "<I", self.d, p)
                if v == 0:
                    break
                if v >> (63 if self.is64 else 31):
                    funcs.append(f"#{v & 0xFFFF}")
                else:
                    funcs.append(self.cstr((v & 0x7FFFFFFF) + 2))
                p += step
            out.append((self.cstr(name), funcs))
            o += 20
        return out

    def exports(self):
        rva, size = self.dirs[0]
        if not rva:
            return None
        o = self.off(rva)
        (_c, _t, _maj, _min, name, base, nfun, nnames, afun, anames, aord) = struct.unpack_from("<IIHHIIIIIII", self.d, o)
        names = []
        for i in range(nnames):
            nrva = struct.unpack_from("<I", self.d, self.off(anames) + 4 * i)[0]
            ordi = struct.unpack_from("<H", self.d, self.off(aord) + 2 * i)[0]
            frva = struct.unpack_from("<I", self.d, self.off(afun) + 4 * ordi)[0]
            fwd = self.cstr(frva) if rva <= frva < rva + size else None   # a forwarder: the "address" points at a string
            names.append((self.cstr(nrva), base + ordi, frva, fwd))
        return self.cstr(name), sorted(names)

    def resources(self):
        """list of (type, name, lang, rva, size)"""
        rva, size = self.dirs[2]
        if not rva:
            return []
        root = self.off(rva)
        d = self.d
        out = []

        def entries(o):
            nn, ni = struct.unpack_from("<HH", d, o + 12)
            res = []
            for i in range(nn + ni):
                nm, off = struct.unpack_from("<II", d, o + 16 + 8 * i)
                if nm & 0x80000000:
                    p = root + (nm & 0x7FFFFFFF)
                    (ln,) = struct.unpack_from("<H", d, p)
                    nm = d[p + 2:p + 2 + 2 * ln].decode("utf-16-le")
                res.append((nm, off))
            return res

        for t, toff in entries(root):
            for n, noff in entries(root + (toff & 0x7FFFFFFF)):
                for lg, loff in entries(root + (noff & 0x7FFFFFFF)):
                    drva, dsize, _cp, _r = struct.unpack_from("<IIII", d, root + (loff & 0x7FFFFFFF))
                    out.append((t, n, lg, drva, dsize))
        return sorted(out, key=lambda r: (str(r[0]).zfill(8), str(r[1]).zfill(8)))

    def resource_bytes(self, r):
        o = self.off(r[3])
        return self.d[o:o + r[4]]

    def string_table(self):
        res = {}
        for r in self.resources():
            if r[0] == 6:
                b = self.resource_bytes(r)
                p = 0
                for k in range(16):
                    (ln,) = struct.unpack_from("<H", b, p)
                    s = b[p + 2:p + 2 + 2 * ln].decode("utf-16-le")
                    if ln:
                        res[(r[1] - 1) * 16 + k] = s
                    p += 2 + 2 * ln
        return dict(sorted(res.items()))


def wide_strings(data, minlen=4):
    out, i, n = [], 0, len(data)
    while i + 1 < n:
        j = i
        while j + 1 < n and 32 <= data[j] < 127 and data[j + 1] == 0:
            j += 2
        if (j - i) // 2 >= minlen:
            out.append(data[i:j:2].decode())
        i = j + 2 if j > i else i + 1
    return out


def menu_items(b):
    """a classic MENU template: version, header size, then items; a popup has flags 0x10 and no ID, 0x80 marks the last item of a list"""
    (_ver, hsize) = struct.unpack_from("<HH", b, 0)
    p = 4 + hsize
    items, depth = [], 0
    while p < len(b):
        (flags,) = struct.unpack_from("<H", b, p)
        p += 2
        if flags & 0x10:
            ident = None
        else:
            (ident,) = struct.unpack_from("<H", b, p)
            p += 2
        end = p
        while b[end:end + 2] != b"\0\0":
            end += 2
        text = b[p:end].decode("utf-16-le")
        p = end + 2
        items.append((depth, ident, text))
        if flags & 0x10:
            depth += 1
        elif flags & 0x80:
            depth -= 1
    return items


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    cmd, path = sys.argv[1:3]
    p = PE(path)
    if cmd == "headers":
        print(f"machine     {p.machine:#06x} ({'x86-64' if p.machine == 0x8664 else 'other'})")
        print(f"format      {'PE32+' if p.is64 else 'PE32'}")
        print(f"subsystem   {p.subsystem} ({ {2: 'GUI', 3: 'console'}.get(p.subsystem, 'other') })")
        print(f"image base  {p.base:#x}")
        print(f"entry rva   {p.entry:#x}")
        print(f"dll         {'yes' if p.chars & 0x2000 else 'no'}")
        for n, va, vs, raw, rs in p.sections:
            print(f"section {n:<8} rva {va:#08x}  vsize {vs:#07x}")
    elif cmd == "imports":
        for dll, funcs in p.imports():
            print(f"{dll} ({len(funcs)})")
            for f in funcs:
                print(f"    {f}")
    elif cmd == "exports":
        e = p.exports()
        if e is None:
            print("no exports")
        else:
            print(e[0])
            for n, o, rva, fwd in e[1]:
                print(f"    {n}  ordinal {o}  " + (f"forwarded to {fwd}" if fwd else f"rva {rva:#x}"))
    elif cmd == "resources":
        for t, n, lg, rva, size in p.resources():
            print(f"{RT.get(t, t) if isinstance(t, int) else t:<10} {n!s:<8} lang {lg:#06x}  {size} bytes")
    elif cmd == "strings":
        for k, s in p.string_table().items():
            print(f"{k}: {s}")
    elif cmd == "menu":
        for r in p.resources():
            if r[0] == 4:
                for depth, ident, text in menu_items(p.resource_bytes(r)):
                    label = text.replace("\t", "  ").replace("&", "") or "-----"
                    print(f"{'    ' * depth}{label}" + ("" if ident is None else f"   id {ident}"))
    elif cmd == "raw":
        t, n = int(sys.argv[3]), int(sys.argv[4])
        for r in p.resources():
            if r[0] == t and r[1] == n:
                sys.stdout.buffer.write(p.resource_bytes(r))
    elif cmd == "wide":
        for s in wide_strings(p.d):
            print(s)
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
