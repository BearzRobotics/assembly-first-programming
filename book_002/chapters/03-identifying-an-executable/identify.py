#!/usr/bin/env python3
"""identify.py - say what a file is from its bytes alone (Book 2, Chapter 3).

    python3 identify.py FILE [FILE ...]        a report for each file
    python3 identify.py --entropy FILE         only the entropy of the whole file, one decimal

It knows ELF, PE, Java class files, Mach-O headers and scripts, and it does not trust a file's name.
The script is built up in stages in the chapter; every stage is a function you can read on its own.
"""
import math
import struct
import sys

# ---------------------------------------------------------------- stage 1: magic numbers
MAGIC = [
    (b"\x7fELF", "ELF"),
    (b"MZ", "PE (MZ header)"),
    (b"\xca\xfe\xba\xbe", "Java class or Mach-O universal"),   # the same four bytes for two formats: see stage 6
    (b"\xcf\xfa\xed\xfe", "Mach-O 64-bit, little-endian"),
    (b"\xce\xfa\xed\xfe", "Mach-O 32-bit, little-endian"),
    (b"#!", "script"),
    (b"\x1f\x8b", "gzip"),
    (b"PK\x03\x04", "zip"),
]


def magic_name(data):
    for prefix, name in MAGIC:
        if data.startswith(prefix):
            return name
    return None


# ---------------------------------------------------------------- stage 2: the ELF header
MACHINES = {3: "x86 (32-bit)", 40: "ARM (32-bit)", 62: "x86-64", 83: "AVR", 183: "AArch64", 243: "RISC-V"}
ET = {1: "relocatable object", 2: "executable (fixed address)", 3: "ET_DYN", 4: "core file"}


def elf_header(data):
    bits = {1: 32, 2: 64}.get(data[4])
    endian = {1: "<", 2: ">"}.get(data[5])
    if bits is None or endian is None:
        return None
    if bits == 64:
        f = struct.unpack_from(endian + "HHIQQQIHHHHHH", data, 16)
    else:
        f = struct.unpack_from(endian + "HHIIIIIHHHHHH", data, 16)
    keys = "type machine version entry phoff shoff flags ehsize phentsize phnum shentsize shnum shstrndx".split()
    h = dict(zip(keys, f))
    h.update(bits=bits, endian=endian, little=(endian == "<"))
    return h


# ---------------------------------------------------------------- stage 3: segments and the dynamic section
PT_LOAD, PT_DYNAMIC, PT_INTERP = 1, 2, 3
DT_NEEDED, DT_STRTAB, DT_FLAGS_1 = 1, 5, 0x6FFFFFFB
DF_1_PIE = 0x08000000


def program_headers(data, h):
    out = []
    for i in range(h["phnum"]):
        off = h["phoff"] + i * h["phentsize"]
        if h["bits"] == 64:
            t, fl, o, va, pa, fs, ms, al = struct.unpack_from(h["endian"] + "IIQQQQQQ", data, off)
        else:
            t, o, va, pa, fs, ms, fl, al = struct.unpack_from(h["endian"] + "IIIIIIII", data, off)
        out.append(dict(type=t, flags=fl, offset=o, vaddr=va, filesz=fs, memsz=ms))
    return out


def vaddr_to_offset(phdrs, va):
    for p in phdrs:
        if p["type"] == PT_LOAD and p["vaddr"] <= va < p["vaddr"] + p["filesz"]:
            return va - p["vaddr"] + p["offset"]
    return None


def cstring(data, off):
    end = data.index(b"\0", off)
    return data[off:end].decode("latin-1")


def dynamic_info(data, h, phdrs):
    """(list of DT_NEEDED names, DT_FLAGS_1 value) from the PT_DYNAMIC segment; ([], 0) if there is none."""
    dyn = [p for p in phdrs if p["type"] == PT_DYNAMIC]
    if not dyn:
        return [], 0
    size = 16 if h["bits"] == 64 else 8
    fmt = h["endian"] + ("qQ" if h["bits"] == 64 else "iI")
    entries = []
    for off in range(dyn[0]["offset"], dyn[0]["offset"] + dyn[0]["filesz"], size):
        tag, val = struct.unpack_from(fmt, data, off)
        if tag == 0:
            break
        entries.append((tag, val))
    strtab = next((v for t, v in entries if t == DT_STRTAB), None)
    base = vaddr_to_offset(phdrs, strtab) if strtab is not None else None
    needed = [cstring(data, base + v) for t, v in entries if t == DT_NEEDED] if base is not None else []
    flags1 = next((v for t, v in entries if t == DT_FLAGS_1), 0)
    return needed, flags1


# ---------------------------------------------------------------- stage 4: sections (stripped? which compiler? build id?)
def sections(data, h):
    """{name: (offset, size)}; empty if the file has no section header table (it may have been packed or its table cut off)."""
    if h["shnum"] == 0 or h["shoff"] == 0:
        return {}
    raw = []
    for i in range(h["shnum"]):
        off = h["shoff"] + i * h["shentsize"]
        if h["bits"] == 64:
            name, typ, fl, addr, o, size = struct.unpack_from(h["endian"] + "IIQQQQ", data, off)
        else:
            name, typ, fl, addr, o, size = struct.unpack_from(h["endian"] + "IIIIII", data, off)
        raw.append((name, o, size))
    stroff = raw[h["shstrndx"]][1]
    return {cstring(data, stroff + n): (o, s) for n, o, s in raw}


def compiler_comment(data, secs):
    if ".comment" not in secs:
        return None
    o, s = secs[".comment"]
    return data[o:o + s].split(b"\0")[0].decode("latin-1")


def build_id_length(data, secs):
    if ".note.gnu.build-id" not in secs:
        return None
    o, s = secs[".note.gnu.build-id"]
    namesz, descsz, _ = struct.unpack_from("<III", data, o)
    return descsz


# ---------------------------------------------------------------- stage 5: PE
SUBSYSTEMS = {1: "native", 2: "Windows GUI", 3: "Windows console", 10: "EFI application", 11: "EFI boot driver"}
PE_MACHINES = {0x14C: "x86 (32-bit)", 0x8664: "x86-64", 0xAA64: "AArch64", 0x1C4: "ARM (Thumb-2)"}


def pe_info(data):
    lfanew = struct.unpack_from("<I", data, 0x3C)[0]
    if data[lfanew:lfanew + 4] != b"PE\0\0":
        return None
    machine, nsec, _, _, _, optsize, characteristics = struct.unpack_from("<HHIIIHH", data, lfanew + 4)
    opt = lfanew + 24
    magic = struct.unpack_from("<H", data, opt)[0]
    plus = magic == 0x20B
    entry = struct.unpack_from("<I", data, opt + 16)[0]
    subsystem = struct.unpack_from("<H", data, opt + 68)[0]
    dd_off = opt + (112 if plus else 96)
    ndd = struct.unpack_from("<I", data, dd_off - 4)[0]
    dirs = [struct.unpack_from("<II", data, dd_off + 8 * i) for i in range(min(ndd, 16))]
    secs = []
    sec_off = opt + optsize
    for i in range(nsec):
        name, vsize, va, rawsize, rawptr = struct.unpack_from("<8sIIII", data, sec_off + 40 * i)
        secs.append((name.rstrip(b"\0").decode("latin-1"), va, max(vsize, 0), rawptr, rawsize))
    return dict(machine=machine, plus=plus, entry=entry, subsystem=subsystem, dirs=dirs, secs=secs,
                dll=bool(characteristics & 0x2000))


def rva_to_offset(secs, rva):
    for name, va, vsize, rawptr, rawsize in secs:
        if va <= rva < va + max(vsize, rawsize):
            return rva - va + rawptr
    return None


def pe_imports(data, p):
    rva, size = p["dirs"][1] if len(p["dirs"]) > 1 else (0, 0)
    off = rva_to_offset(p["secs"], rva) if rva else None
    names = []
    while off is not None:
        _, _, _, name_rva, _ = struct.unpack_from("<IIIII", data, off)
        if name_rva == 0:
            break
        names.append(cstring(data, rva_to_offset(p["secs"], name_rva)))
        off += 20
    return names


# ---------------------------------------------------------------- stage 6: entropy and packers
def entropy(data):
    if not data:
        return 0.0
    counts = [0] * 256
    for b in data:
        counts[b] += 1
    n = len(data)
    return -sum(c / n * math.log2(c / n) for c in counts if c)


def packer_hint(data):
    if b"UPX!" in data:
        return "UPX"
    return None


# ---------------------------------------------------------------- the report
def report(path):
    data = open(path, "rb").read()
    lines = [path]
    kind = magic_name(data)
    if kind == "ELF":
        h = elf_header(data)
        if h is None:
            return lines + ["  ELF magic, but the class or data byte is invalid: damaged, or not really an ELF file"]
        lines.append(f"  format:    ELF, {h['bits']}-bit, {'little' if h['little'] else 'big'}-endian")
        lines.append(f"  machine:   {MACHINES.get(h['machine'], 'machine number %d' % h['machine'])}")
        phdrs = program_headers(data, h)
        interp = next((p for p in phdrs if p["type"] == PT_INTERP), None)
        needed, flags1 = dynamic_info(data, h, phdrs)
        if h["type"] == 3:
            what = "PIE executable" if flags1 & DF_1_PIE else "shared library"
        else:
            what = ET.get(h["type"], "type %d" % h["type"])
        lines.append(f"  kind:      {what}")
        if interp:
            lines.append(f"  linking:   dynamic (interpreter {cstring(data, interp['offset'])}; needs {', '.join(needed) or 'nothing'})")
        elif any(p["type"] == PT_DYNAMIC for p in phdrs):
            lines.append(f"  linking:   dynamic, no interpreter (needs {', '.join(needed) or 'nothing'})")
        else:
            lines.append("  linking:   static (no interpreter, no dynamic section)")
        secs = sections(data, h)
        if not secs:
            lines.append("  sections:  none (no section header table)")
        else:
            lines.append("  symbols:   " + ("not stripped (.symtab present)" if ".symtab" in secs else "stripped (no .symtab)"))
            cc = compiler_comment(data, secs)
            if cc:
                lines.append(f"  compiler:  {cc}")
            bl = build_id_length(data, secs)
            if bl:
                lines.append(f"  build-id:  present ({bl} bytes)")
        packer = packer_hint(data)
    elif kind == "PE (MZ header)":
        p = pe_info(data)
        if p is None:
            return lines + ["  MZ header, but no PE signature where e_lfanew points: a DOS program, or damaged"]
        lines.append(f"  format:    PE{'32+' if p['plus'] else '32'} ({'DLL' if p['dll'] else 'executable'})")
        lines.append(f"  machine:   {PE_MACHINES.get(p['machine'], 'machine number 0x%x' % p['machine'])}")
        lines.append(f"  subsystem: {SUBSYSTEMS.get(p['subsystem'], 'number %d' % p['subsystem'])}")
        lines.append(f"  sections:  {', '.join(s[0] for s in p['secs'])}")
        imports = pe_imports(data, p)
        lines.append(f"  imports:   {', '.join(imports) or 'none'}")
        clr = p["dirs"][14] if len(p["dirs"]) > 14 else (0, 0)
        lines.append("  runtime:   " + ("managed (.NET: the CLR header is present)" if clr[0] else "native (no CLR header)"))
        packer = packer_hint(data)
    elif kind == "Java class or Mach-O universal":
        minor, major = struct.unpack_from(">HH", data, 4)
        if major >= 45:
            lines.append(f"  format:    Java class file, version {major}.{minor} (Java {major - 44})")
            lines.append("  runtime:   managed (JVM bytecode)")
        else:
            lines.append(f"  format:    Mach-O universal (fat) binary with {major + (minor << 16)} architectures")
        packer = None
    elif kind and kind.startswith("Mach-O"):
        cputype, _, filetype = struct.unpack_from("<III", data, 4)
        cpu = {0x01000007: "x86-64", 0x0100000C: "AArch64"}.get(cputype, "cpu 0x%x" % cputype)
        ft = {1: "object file", 2: "executable", 6: "dynamic library"}.get(filetype, "type %d" % filetype)
        lines.append(f"  format:    {kind}, {cpu}, {ft} (header only: this chapter cannot run Mach-O files)")
        packer = None
    elif kind == "script":
        lines.append(f"  format:    script, interpreter line: {data.split(b'\n')[0][2:].decode('latin-1').strip()}")
        packer = None
    elif kind:
        lines.append(f"  format:    {kind}")
        packer = None
    else:
        lines.append("  format:    unknown (no known magic number)")
        packer = None
    e = entropy(data)
    lines.append(f"  entropy:   {e:.1f} bits per byte")
    verdict = "no"
    if packer:
        verdict = f"yes ({packer} marker found)"
    elif e > 7.2:
        verdict = "maybe: the bytes look compressed or encrypted"
    lines.append(f"  packed:    {verdict}")
    return lines


def main(argv):
    if len(argv) == 3 and argv[1] == "--entropy":
        print(f"{entropy(open(argv[2], 'rb').read()):.1f}")
        return 0
    if len(argv) < 2:
        print(__doc__)
        return 2
    for path in argv[1:]:
        print("\n".join(report(path)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
