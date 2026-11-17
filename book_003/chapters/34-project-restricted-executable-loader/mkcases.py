#!/usr/bin/env python3
"""mkcases.py - build the corpus the acceptance test uses: the good guests (copied), and one file for each reason a loader must
refuse, made by damaging one field of a good guest at a time.

    python3 mkcases.py OUTDIR      writes OUTDIR/good/*, OUTDIR/bad/*, OUTDIR/bad.json (file name -> the refusal code expected)

The damage is done on a copy: struct offsets are those of the ELF64 file format (the Elf64_Ehdr, Elf64_Phdr and Elf64_Dyn
structures of the ELF specification, cached in reference/manuals/vendor/elf-tis-1.2.pdf and, for 64 bits, the System V ABI)."""
import json, os, shutil, struct, sys

BIN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "zig-out", "bin")
GOOD = ["hello", "hello_pie", "pie_rel_pie", "args", "exit7", "bss", "spin", "hog", "forbidden", "badwrite", "crash"]


def rd(b, off, fmt):
    return struct.unpack_from("<" + fmt, b, off)[0]


def wr(b, off, fmt, v):
    struct.pack_into("<" + fmt, b, off, v)


def phdrs(b):
    phoff, phnum = rd(b, 32, "Q"), rd(b, 56, "H")
    return [phoff + 56 * i for i in range(phnum)]


def loads(b):
    return [p for p in phdrs(b) if rd(b, p, "I") == 1]


def dynamic_entries(b):
    """(offset of the entry in the file, tag) for each entry of the first PT_DYNAMIC, using the file offset the header gives."""
    for p in phdrs(b):
        if rd(b, p, "I") == 2:
            off, size = rd(b, p + 8, "Q"), rd(b, p + 32, "Q")
            return [(off + k * 16, rd(b, off + k * 16, "Q")) for k in range(size // 16)]
    raise SystemExit("no PT_DYNAMIC")


def rela_entries(b):
    rela = size = None
    for o, tag in dynamic_entries(b):
        if tag == 7:
            rela = rd(b, o + 8, "Q")
        if tag == 8:
            size = rd(b, o + 8, "Q")
    # the segment holding the table: file offset = vaddr - segment vaddr + segment offset
    for p in loads(b):
        va, off, fsz = rd(b, p + 16, "Q"), rd(b, p + 8, "Q"), rd(b, p + 32, "Q")
        if va <= rela < va + fsz:
            base = off + (rela - va)
            return [base + 24 * k for k in range(size // 24)]
    raise SystemExit("no relocation table")


def make(name, code, source, edit):
    b = bytearray(open(os.path.join(BIN, source), "rb").read())
    out = edit(b) or b
    open(os.path.join(OUT, "bad", name), "wb").write(bytes(out))
    CASES[name] = code


def main():
    global OUT, CASES
    OUT = sys.argv[1]
    CASES = {}
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(os.path.join(OUT, "good"))
    os.makedirs(os.path.join(OUT, "bad"))
    for g in GOOD:
        shutil.copy(os.path.join(BIN, g), os.path.join(OUT, "good", g))
        os.chmod(os.path.join(OUT, "good", g), 0o755)

    make("not-elf", "E_MAGIC", "hello", lambda b: b.__setitem__(0, 0x7E))
    make("elf32", "E_CLASS", "hello", lambda b: b.__setitem__(4, 1))
    make("big-endian", "E_DATA", "hello", lambda b: b.__setitem__(5, 2))
    make("version-2", "E_VERSION", "hello", lambda b: wr(b, 20, "I", 2))
    make("relocatable", "E_TYPE", "hello", lambda b: wr(b, 16, "H", 1))
    make("arm64", "E_MACHINE", "hello", lambda b: wr(b, 18, "H", 183))
    make("phentsize", "E_PHENT", "hello", lambda b: wr(b, 54, "H", 32))
    make("no-phdrs", "E_PHNUM", "hello", lambda b: wr(b, 56, "H", 0))
    make("header-only", "E_TRUNC", "hello", lambda b: b[:40])
    make("phdrs-past-end", "E_TRUNC", "hello", lambda b: wr(b, 32, "Q", len(b) - 20))

    def interp(b):
        for p in phdrs(b):
            if rd(b, p, "I") == 0x6474E550:  # PT_GNU_EH_FRAME becomes PT_INTERP
                wr(b, p, "I", 3)
    make("interp", "E_INTERP", "hello", interp)
    make("tls", "E_TLS", "tlsuse", lambda b: None)

    def unknown(b):
        wr(b, phdrs(b)[-1], "I", 0x70000001)  # the last program header (GNU_STACK) gets an unknown type
    make("unknown-phdr", "E_PHTYPE", "hello", unknown)

    def no_load(b):
        for p in loads(b):
            wr(b, p, "I", 0)
    make("no-load", "E_NLOAD", "hello", no_load)

    def five_loads(b):  # more than four PT_LOAD: turn four other headers into loads (the file has the room: hello has 5 headers)
        for p in phdrs(b):
            wr(b, p, "I", 1)
    make("too-many-loads", "E_NLOAD", "hello", five_loads)

    def trunc_seg(b):
        return b[: rd(b, loads(b)[1], "Q") + 8 + 0]  # cut inside the file bytes of the second segment (offset + 8 is in it)
    def cut(b):
        p = loads(b)[1]
        return b[: rd(b, p + 8, "Q") + 4]
    make("segment-past-end", "E_SEGFILE", "hello", cut)

    def memsz_small(b):
        p = loads(b)[1]
        wr(b, p + 40, "Q", 1)  # memsz < filesz
    make("memsz-below-filesz", "E_SEGFILE", "hello", memsz_small)

    def misalign(b):
        p = loads(b)[1]
        wr(b, p + 16, "Q", rd(b, p + 16, "Q") + 16)
        wr(b, p + 24, "Q", rd(b, p + 24, "Q") + 16)
    make("misaligned", "E_SEGALIGN", "hello", misalign)

    def wx(b):
        p = loads(b)[1]
        wr(b, p + 4, "I", rd(b, p + 4, "I") | 2)  # the code segment also writable
    make("writable-and-executable", "E_WX", "hello", wx)

    def stackx(b):
        for p in phdrs(b):
            if rd(b, p, "I") == 0x6474E551:
                wr(b, p + 4, "I", 7)
    make("executable-stack", "E_WX", "hello", stackx)

    def low(b):
        for p in loads(b):
            wr(b, p + 16, "Q", rd(b, p + 16, "Q") - 0x3F8000)
            wr(b, p + 24, "Q", rd(b, p + 24, "Q") - 0x3F8000)
        wr(b, 24, "Q", rd(b, 24, "Q") - 0x3F8000)
    make("below-64k", "E_SEGRANGE", "hello", low)

    def huge(b):
        p = loads(b)[1]
        wr(b, p + 40, "Q", 128 << 20)
    make("huge-memsz", "E_SEGRANGE", "hello", huge)

    def overlap(b):
        a, c = loads(b)[1], loads(b)[2] if len(loads(b)) > 2 else None
        # the second and the first load segment on the same pages: give the second one the first one's address (still congruent)
        p0 = loads(b)[0]
        wr(b, a + 16, "Q", rd(b, p0 + 16, "Q") + (rd(b, a + 8, "Q") - rd(b, p0 + 8, "Q")))
    make("overlapping", "E_OVERLAP", "hello", overlap)

    make("entry-outside", "E_ENTRY", "hello", lambda b: wr(b, 24, "Q", 0x500000))

    def needed(b):  # a DT_NEEDED entry in the dynamic section of the position-independent program
        for o, tag in dynamic_entries(b):
            if tag == 30:  # DT_FLAGS
                wr(b, o, "Q", 1)
                return
    make("needs-library", "E_DYNAMIC", "pie_rel_pie", needed)

    def reltype(b):
        wr(b, rela_entries(b)[0] + 8, "Q", 1)  # R_X86_64_64 (needs a symbol)
    make("unsupported-relocation", "E_RELOC", "pie_rel_pie", reltype)

    def relrange(b):
        wr(b, rela_entries(b)[0], "Q", 0x100)  # inside the read-only first segment
    make("relocation-in-read-only", "E_RELOCRANGE", "pie_rel_pie", relrange)

    def toobig(b):
        return bytes(b) + b"\0" * ((16 << 20) + 1 - len(b))
    make("larger-than-16mib", "E_SIZE", "hello", toobig)

    json.dump(CASES, open(os.path.join(OUT, "bad.json"), "w"), indent=1, sort_keys=True)
    print(f"{len(GOOD)} good programs, {len(CASES)} files that must be refused")


main()
