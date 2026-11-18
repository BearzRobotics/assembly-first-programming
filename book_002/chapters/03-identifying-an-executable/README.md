# Chapter 3 — Identifying an Executable

**Prerequisites:** the habits of [Book 1, Chapter 24](../../../book_001/chapters/24-linking/README.md) (you read an ELF file with `readelf` and `nm` there) and one look at a PE file in [Book 1, §25.13](../../../book_001/chapters/25-c-ffi/README.md). Book 2, Chapter 1 (the investigation workflow) and Chapter 2 (the workbench: the tools used here are all installed by it, and the Linux/WSL setup is [Appendix A of Book 1](../../../book_001/appendices/A-linux-wsl-setup.md)).

**By the end of this chapter you can:**
- Say what a file is from its **bytes**, not its name, and check your answer with a second tool.
- Read an ELF header and a PE header by hand, and say which **architecture**, **bitness**, **endianness** and **kind** (program, PIE program, shared library) a file has.
- Tell **static** from **dynamic** linking, a **PIE** from a shared library, and a **stripped** binary from an unstripped one.
- Find the **compiler** that built a binary and its **build id**.
- Notice a **packed** executable, and unpack the common kind.
- Decide whether a file is **native** code or **managed** (bytecode), and say what you can and cannot conclude.
- Write a small tool, `identify.py`, that does all of that, and test it.

<!-- diagrams: 4 -->

## 3.1 Start with the bytes

Every investigation begins with a question that sounds too simple: *what is this file?* A file's name is a hint a person typed. The bytes are the evidence. This chapter's `out/` directory (made by `make`) holds a collection of files; the first one is called `notes.txt`.

<!-- run: file -b out/notes.txt | cut -d, -f1-2 -->
```text
$ file -b out/notes.txt | cut -d, -f1-2
ELF 64-bit LSB pie executable, x86-64
```

It is a program. I made it by copying `hello_pie` to a new name (the `Makefile` has the line). `file` does not look at the name at all: it reads the first bytes and compares them with a database of **magic numbers**.

<!-- run: xxd -l 16 out/notes.txt -->
```text
$ xxd -l 16 out/notes.txt
00000000: 7f45 4c46 0201 0100 0000 0000 0000 0000  .ELF............
```

The first four bytes, `7f 45 4c 46`, are `0x7f` and then the letters `E`, `L`, `F`. Every ELF file starts that way (the format's own specification, `man 5 elf`, says so). The bytes after them are the start of the header, and we come back to them in §3.3.

> **Look it up.** `man 1 file` describes what `file` does and where its database lives (`man 5 magic`). On this machine the database is `/usr/share/misc/magic.mgc`. Read one rule in `man 5 magic` before you trust a tool you did not write: it is a list of "at offset N there are these bytes" tests, and nothing more.

Three other files in `out/` lie about themselves in other ways, and `file` sees through all of them:

<!-- run: file -b out/noise.bin out/script.sh -->
```text
$ file -b out/noise.bin out/script.sh
data
POSIX shell script, ASCII text executable
```

`noise.bin` is 8,192 bytes of pseudo-random numbers (the `Makefile` writes them with a fixed seed). No rule matches, so `file` says `data`: "I do not know". That is an honest answer, and you will see it again for packed and encrypted files in §3.9. `script.sh` begins with `#!`, the two bytes that tell the kernel to hand the file to an interpreter (`/bin/sh` here).

## 3.2 The first stage of `identify.py`

I want a tool that I understand byte by byte and can extend, so we build one. It is a single Python file, [`identify.py`](identify.py). Its first stage is a table of magic numbers:

<!-- listing: identify.py:14-31 -->
```python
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
```

A check that says only "the bytes start with X" is weak, and the table already shows why: the four bytes `ca fe ba be` start **two different formats**, a Java class file and a macOS "universal" (fat) binary. A tool must look at the fields after the magic number to decide, and §3.7 does. A magic number is where identification **starts**.

> **Why Python?** The tool needs to read binary fields and print text, and Python's `struct` module does the first in one line. Nothing in this book depends on Python except this tool and the tests, and every fact it prints can be checked with a standard tool, which is how the tests check it.

## 3.3 ELF at a glance: the header

An ELF file has a fixed 64-byte header (52 bytes for a 32-bit file), then two tables the header points to, and then the contents the tables describe:

```text
 offset 0      +----------------------------------+
               |  ELF header (64 bytes)           |  magic, class, endianness, type, machine,
               |                                  |  entry point, where the two tables are
 e_phoff       +----------------------------------+
               |  program header table            |  SEGMENTS: what the loader maps into memory
               |  (e_phnum entries of 56 bytes)   |  (read by the kernel and the dynamic loader)
               +----------------------------------+
               |                                  |
               |  the contents: code, data,       |  every section lives inside some segment
               |  tables, strings, notes ...      |  (and some bytes belong to no section)
               |                                  |
 e_shoff       +----------------------------------+
               |  section header table            |  SECTIONS: names for the pieces
               |  (e_shnum entries of 64 bytes)   |  (read by linkers, debuggers, tools like this one)
               +----------------------------------+
```

The two tables are two **views** of the same bytes. The loader needs only the program headers (segments); a file can run with no section headers at all, and §3.9 shows one that does. Tools like `nm` and `objdump` need the sections.

The header's fields, as `readelf` prints them for `hello_pie`:

<!-- run: readelf -h out/hello_pie | sed -n '2,13p;17p;19p' -->
```text
$ readelf -h out/hello_pie | sed -n '2,13p;17p;19p'
  Magic:   7f 45 4c 46 02 01 01 00 00 00 00 00 00 00 00 00 
  Class:                             ELF64
  Data:                              2's complement, little endian
  Version:                           1 (current)
  OS/ABI:                            UNIX - System V
  ABI Version:                       0
  Type:                              DYN (Position-Independent Executable file)
  Machine:                           Advanced Micro Devices X86-64
  Version:                           0x1
  Entry point address:               0x1060
  Start of program headers:          64 (bytes into file)
  Start of section headers:          13968 (bytes into file)
  Number of program headers:         14
  Number of section headers:         31
```

Reading it as a detective:

- **Class** `ELF64` is the *file format's* word size: the header fields are 8 bytes wide. It is not always the same as the CPU's: an ELF **32-bit** file is how the AVR microcontroller of Book 1, Chapter 29 is described, and the AVR is an 8-bit CPU (§3.8).
- **Data** says the integers in the file are little-endian: byte 5 of the file, `01`, in the `xxd` dump above.
- **Machine** is a number (62 here, `EM_X86_64`) from a table the standards bodies keep. The header file `/usr/include/elf.h` lists them: `EM_AVR` is 83 and `EM_RISCV` is 243. Our tool has a small table.
- **Type** `DYN` means "position-independent": the file can be loaded at any address. A normal program of the 1990s was `EXEC`, loaded at a fixed address; a modern default build is `DYN` and the **kernel** picks the address (that is what PIE, *position-independent executable*, means). `DYN` is also the type of a **shared library**, which is the trap in the next section.
- **Entry point** `0x1060` is an *offset from wherever the file is loaded* for a PIE, and an absolute address for a fixed-address program.

The second stage of the tool reads exactly those fields:

<!-- listing: identify.py:34-51 -->
```python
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
```

> **Look it up.** `man 5 elf` describes every field, and the System V ABI ("gABI") is the original specification: <https://refspecs.linuxfoundation.org/elf/gabi4+/contents.html> (the "Object Files" chapter). Find `e_type` and the list of values: our tool prints `executable (fixed address)` for the value 2 and calls 3 `ET_DYN` until it has looked deeper.

## 3.4 Segments: what the loader sees, and static versus dynamic

The program headers say what to do with the file's bytes at load time. For `hello_pie`:

<!-- run: readelf -lW out/hello_pie | sed -n '5,12p' -->
```text
$ readelf -lW out/hello_pie | sed -n '5,12p'

Program Headers:
  Type           Offset   VirtAddr           PhysAddr           FileSiz  MemSiz   Flg Align
  PHDR           0x000040 0x0000000000000040 0x0000000000000040 0x000310 0x000310 R   0x8
  INTERP         0x000374 0x0000000000000374 0x0000000000000374 0x00001c 0x00001c R   0x1
      [Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]
  LOAD           0x000000 0x0000000000000000 0x0000000000000000 0x000608 0x000608 R   0x1000
  LOAD           0x001000 0x0000000000001000 0x0000000000001000 0x000175 0x000175 R E 0x1000
```

The types that matter for identification:

| Type | Meaning | What it tells you |
|---|---|---|
| `LOAD` | map these bytes into memory (with these permissions) | the permissions: `R`, `R E` (code), `RW` (data) |
| `INTERP` | "start me with *this* program" | the file is **dynamically linked**: the named **dynamic loader** (`ld-linux`) runs first, loads the libraries, then jumps to the program |
| `DYNAMIC` | where the dynamic-linking tables are | libraries needed, symbols, flags |
| `NOTE` | notes | the build id, the ABI version |

```text
 execve("out/hello_pie")
       |
       v
 the kernel reads the program headers
       |
       +-- no INTERP  -->  map the LOAD segments, jump to the entry point         (a static program)
       |
       +-- INTERP     -->  map the LOAD segments AND the named dynamic loader,
                           start the LOADER first
                                  |
                                  v
                           ld-linux reads DYNAMIC, finds NEEDED = libc.so.6, maps it,
                           resolves the imported names (puts, ...), then jumps to the
                           program's entry point
```

So **static versus dynamic** is a question about program headers: no `INTERP` and no `DYNAMIC` means a statically linked program, a complete program that needs nothing from the system but the kernel. Compare the two builds of the same `hello.c`:

<!-- run: wc -c out/hello_pie out/hello_static -->
```text
$ wc -c out/hello_pie out/hello_static
 15952 out/hello_pie
816880 out/hello_static
832832 total
```

<!-- expect: python3 -c "import os; print(os.path.getsize('out/hello_static') // os.path.getsize('out/hello_pie'))" => 51 -->
The static one is more than fifty times larger (51 times, by integer division), because it contains the part of the C library it uses. That is the first thing you will notice when you meet one, and the reason a static binary is *harder to read*: most of its code is the library's, not the author's (Chapter 6 returns to this).

**PIE versus shared library.** Both are type `DYN`. The *dynamic section* tells them apart: a PIE program has the flag `DF_1_PIE` (bit `0x08000000` of the tag `DT_FLAGS_1`, defined in `elf.h`); a plain shared library does not.

<!-- run: readelf -d out/hello_pie | grep -E 'NEEDED|FLAGS_1' -->
```text
$ readelf -d out/hello_pie | grep -E 'NEEDED|FLAGS_1'
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
 0x000000006ffffffb (FLAGS_1)            Flags: NOW PIE
```

<!-- run: readelf -d out/libgreet.so | grep -E 'NEEDED|FLAGS_1' || echo "no NEEDED entry, no FLAGS_1 flag" -->
```text
$ readelf -d out/libgreet.so | grep -E 'NEEDED|FLAGS_1' || echo "no NEEDED entry, no FLAGS_1 flag"
no NEEDED entry, no FLAGS_1 flag
```

(The library needs no other library, so it has no `NEEDED` entry, and it has no `FLAGS_1` with `PIE`.) The tempting shortcut "a `DYN` file with an `INTERP` is a program" mostly works, and `libc.so.6` itself is an exception that is both a library *and* executable: if you run it, it prints its version. The flag is the reliable test, and the tool uses it:

<!-- listing: identify.py:54-101 -->
```python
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
```

**Do not use `ldd` on a file you do not trust.** `ldd` lists the libraries a program needs, but the way it does so on Linux is to **run the program's dynamic loader on it** with a flag set, which can execute code from the file. Its own manual page (`man 1 ldd`) warns about this. On an unknown file use `readelf -d FILE | grep NEEDED`, which only reads. On a file you built yourself, such as ours, `ldd` is fine, and shows something the reading approach does not: the libraries *the loader would pick*.

<!-- run: ldd out/hello_pie | awk '{print $1}' -->
```text
$ ldd out/hello_pie | awk '{print $1}'
linux-vdso.so.1
libc.so.6
/lib64/ld-linux-x86-64.so.2
```

## 3.5 Sections: stripped or not, and who made it

Sections have names, and the names answer more questions. The `.symtab` section is the **symbol table**: the names of functions and variables. Programmers usually ship programs without it, with `strip`, because the loader does not need it:

<!-- run: nm out/hello_pie | grep -E ' T (main|_start)$' -->
```text
$ nm out/hello_pie | grep -E ' T (main|_start)$'
0000000000001149 T main
0000000000001060 T _start
```

<!-- run: nm out/hello_stripped -->
```text
$ nm out/hello_stripped
nm: out/hello_stripped: no symbols
```

`out/hello_stripped` is the same program built with `gcc -s`. Its `.text` section (the machine code) is byte for byte the same as the other's (I compared them with `objcopy -O binary -j .text`), and the names are gone. **A stripped binary has no `main`**: finding it is a skill, and it is the subject of Chapter 4 and Chapter 6. What a stripped binary does keep is the **dynamic** symbols (`nm -D` lists them): a dynamically linked program must say which library functions it imports, so `puts` is still there.

<!-- run: nm -D out/hello_stripped | grep ' U ' -->
```text
$ nm -D out/hello_stripped | grep ' U '
                 U __libc_start_main@GLIBC_2.34
                 U puts@GLIBC_2.2.5
```

Two more facts live in sections, and both survive stripping. First, **`.comment`** is a string the compiler leaves for its own record:

<!-- run: readelf -p .comment out/hello_stripped | tail -2 -->
```text
$ readelf -p .comment out/hello_stripped | tail -2
  [     0]  GCC: (Ubuntu 15.2.0-16ubuntu1) 15.2.0
```

This is how you learn which compiler, and which version, built a program: useful because compilers have habits (Chapter 6). It can be wrong, since anybody can edit a section (`objcopy --update-section`), so treat it as a clue, not a proof. Second, **`.note.gnu.build-id`** is a hash of the file's contents that the linker adds: 20 bytes here. Two builds with the same build id are the same bytes; a debugger uses it to match a binary with its separate debug-information file. The value differs from machine to machine for the same source (paths and toolchains differ), so the book does not quote one. Record it in your notes (Chapter 2's habit).

Our tool reads sections in its fourth stage:

<!-- listing: identify.py:104-133 -->
```python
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
```

An ELF file with **no** section header table at all (`e_shnum` is 0) is not necessarily damaged. It is either **hand-crafted**, or **packed** (§3.9), or someone cut the tables off to make life harder for tools like this one. Absence of sections is itself a finding.

## 3.6 PE at a glance

A Windows program is a **PE** (Portable Executable) file. The format looks different but asks the same questions. Its beginning is an old story: every PE file starts with a tiny **MS-DOS program** whose only job, if you run the file under DOS, is to print "This program cannot be run in DOS mode". Its first two bytes are the letters `MZ`, and at offset `0x3c` it holds the file offset of the real header:

<!-- run: xxd -l 2 out/hello.exe; xxd -s 0x3c -l 4 out/hello.exe; xxd -s 0x80 -l 4 out/hello.exe -->
```text
$ xxd -l 2 out/hello.exe; xxd -s 0x3c -l 4 out/hello.exe; xxd -s 0x80 -l 4 out/hello.exe
00000000: 4d5a                                     MZ
0000003c: 8000 0000                                ....
00000080: 5045 0000                                PE..
```

`MZ`; then the number `0x80` (little-endian); then, at offset `0x80`, the bytes `50 45 00 00`, the letters `PE` and two zero bytes. That is the **PE signature**. After it comes a chain of headers, and the chain is the thing to remember:

```text
 offset 0       +-------------------------------+
                | DOS header: "MZ" ... e_lfanew |--+   at offset 0x3c: where the PE signature is
                | (and a DOS stub program)      |  |
 e_lfanew       +-------------------------------+<-+
 (0x80 here)    | "PE\0\0"  (4 bytes)           |
                +-------------------------------+
                | COFF file header (20 bytes)   |  machine, number of sections, characteristics (DLL flag)
                +-------------------------------+
                | optional header               |  (required for programs; "optional" for object files)
                |   magic 0x10b = PE32          |  PE32 or PE32+ (0x20b): 32- or 64-bit
                |   or 0x20b = PE32+            |  entry point (an RVA), subsystem, image base
                |   ...                         |
                |   16 data directories         |  [0] exports  [1] imports  [2] resources  ...
                +-------------------------------+  [14] the .NET (CLR) runtime header
                | section table                 |  .text  .rdata  .data  .idata ...
                +-------------------------------+
                | the sections' contents        |
                +-------------------------------+
```

An **RVA** is a *relative virtual address*: an offset from the address the image is loaded at. To read anything the headers point to, a tool has to find the section whose RVA range contains it and subtract the difference, which is exactly what `vaddr_to_offset` did for ELF and what the next stage does for PE:

<!-- listing: identify.py:136-180 -->
```python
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
```

The facts it reads: the machine type (`x86-64`), **PE32 versus PE32+** (the optional header's magic number: 32-bit versus 64-bit), the **subsystem** (3 is a console program; 2 a graphical one; 10 an **EFI application**: the same PE format is what UEFI firmware runs, [Book 1, Chapter 28](../../../book_001/chapters/28-uefi/README.md)), the **DLL flag** (`0x2000` in the file header's characteristics), and the **import table**: the DLLs and functions the program needs, the PE equivalent of `NEEDED` and `nm -D`.

<!-- run: python3 identify.py out/hello.exe -->
```text
$ python3 identify.py out/hello.exe
out/hello.exe
  format:    PE32+ (executable)
  machine:   x86-64
  subsystem: Windows console
  sections:  .text, .rdata, .idata
  imports:   kernel32.dll
  runtime:   native (no CLR header)
  entropy:   3.2 bits per byte
  packed:    no
```

`hello.exe` is the program of Book 1, §25.13, built here with the same assembly file and GNU `ld`'s PE mode. It imports one DLL, `kernel32.dll`, and has no C runtime: Chapter 15 is about reading PE files properly.

> **Look it up.** Microsoft's PE format document is the authority: <https://learn.microsoft.com/en-us/windows/win32/debug/pe-format>. Find the table of **Windows subsystems** and the **optional header data directories** (index 1 is the import table, index 14 the "CLR Runtime Header"), and the **Characteristics** flags (`IMAGE_FILE_DLL`, `0x2000`). I read each of those three tables in the page and checked the values against the tool's output.

## 3.7 Other formats, and "managed or native?"

**Mach-O**, the format of macOS and iOS programs, begins with the bytes `cf fa ed fe` for a 64-bit file (the number `0xfeedfacf` stored little-endian), followed by the CPU type and the file type. I cannot build or run a Mach-O program here, so `out/macho_header.bin` is **a header I wrote by hand**: 16 bytes, no program inside. It is enough to show that a tool can recognize the format and read the CPU:

<!-- run: python3 identify.py out/macho_header.bin | sed -n '2p' -->
```text
$ python3 identify.py out/macho_header.bin | sed -n '2p'
  format:    Mach-O 64-bit, little-endian, x86-64, executable (header only: this chapter cannot run Mach-O files)
```

and that `file` agrees (`Mach-O 64-bit x86_64 executable`). Everything the book says about Mach-O beyond the magic number is outside what I tested.

**Managed code** is code that is not machine code: it is *bytecode* for a virtual machine, which a runtime (the Java Virtual Machine, the .NET Common Language Runtime) turns into machine code as it runs. For identification the question is: **what will I find if I disassemble the file?** A managed program contains *no* x86 instructions to read; the instructions you want are in another format, and a native disassembler shows nonsense.

A **Java** class file starts with the magic number `ca fe ba be`, then two 16-bit numbers: a minor and a major version. The major version tells you the Java release that compiled it (45 is Java 1.1; the release number is the version minus 44):

<!-- run: xxd -l 8 out/Hello.class -->
```text
$ xxd -l 8 out/Hello.class
00000000: cafe babe 0000 0041                      .......A
```

`00 41` is 65: Java 21 (I compiled it with `--release 21`; the file says what it says, not what machine produced it). The same four bytes start a **Mach-O universal binary** whose next field is the number of architectures in it (a small number: 2 or 3). The tool tells them apart by that number: if the value at offset 6 is 45 or more it is a Java class.

A **.NET** program is a PE file in which data directory 14, the **CLR header**, is not empty. That is exactly the test in the tool's PE branch (`runtime: native (no CLR header)` for `hello.exe`). There is no .NET runtime on this machine, so I **could not build or run a managed PE file**; the test follows Microsoft's PE specification, and I checked it only on a native one.

> **Native, managed, or something else?** For a `.pyc` or a Lua bytecode file the same question applies, and each has its own magic number. The question to ask of any file is the same one: *what interprets these bytes?* Chapter 17 treats managed and virtual-machine programs properly.

## 3.8 Other architectures, other bitnesses

The tool reads `e_machine`, so it also understands the two tiny ELF files built in Book 1, Chapters 29 and 30:

<!-- run: python3 identify.py out/tiny_riscv out/tiny_avr | grep -E '^out|format|machine' -->
```text
$ python3 identify.py out/tiny_riscv out/tiny_avr | grep -E '^out|format|machine'
out/tiny_riscv
  format:    ELF, 64-bit, little-endian
  machine:   RISC-V
out/tiny_avr
  format:    ELF, 32-bit, little-endian
  machine:   AVR
```

An AVR program is a **32-bit ELF file for an 8-bit CPU**: "ELF class" is the width of the *file's* fields, not of the machine's registers. When you read "32-bit" in a report, say which thing is 32 bits wide.

Two other pieces of "architecture" the header does not give you, and that you will want: the **ABI** (`OS/ABI` and, for ARM and RISC-V, flags saying hard-float or soft-float) and the **endianness**, which our tool prints because decoding any other field depends on it (`>` and `<` in the `struct` formats).

## 3.9 Packed executables

A **packer** compresses (or encrypts) a program's code and prepends a small stub that unpacks it in memory when the program starts. Authors pack for honest reasons (a smaller download) and dishonest ones (hiding code from analysis). From the outside, a packed executable looks very different from an ordinary one. ```text
```text
   an ordinary program                 the same program, packed
   +----------------+                  +------------------------+
   | headers        |                  | tiny headers           |
   | code           |      pack        | STUB: the unpacker     |  <-- runs first
   | data           |  ------------->  | one compressed blob    |      (the original code and data)
   | symbols ...    |                  +------------------------+
   +----------------+
                                        at run time the stub decompresses the blob into memory
                                        and jumps to the original program's entry point
```

The lab file is `hello_static` and the same program packed with **UPX**, a common open-source packer:

<!-- run: wc -c out/hello_static out/hello_upx -->
```text
$ wc -c out/hello_static out/hello_upx
 816880 out/hello_static
 340724 out/hello_upx
1157604 total
```

<!-- expect: python3 -c "import os; print(round(100 * (1 - os.path.getsize('out/hello_upx') / os.path.getsize('out/hello_static'))))" => 58 -->
Packing a static program saves about 58 percent here. What does the packed file look like to our tools?

<!-- run: file -b out/hello_upx | cut -d, -f1-5 -->
```text
$ file -b out/hello_upx | cut -d, -f1-5
ELF 64-bit LSB executable, x86-64, version 1 (GNU/Linux), statically linked, no section header
```

**No section header.** The packer removed them (nothing needs them to run). The strings tell the rest:

<!-- run: strings out/hello_upx | grep -m2 UPX -->
```text
$ strings out/hello_upx | grep -m2 UPX
UPX!
$Info: This file is packed with the UPX executable packer http://upx.sf.net $
```

`UPX!` is the packer's own magic number; the second line is a notice it adds to every file. `binwalk`, which scans a file for known signatures at *any* offset, finds the packer's copyright notice (it names "the UPX Team") too:

<!-- expect: binwalk out/hello_upx => the UPX Team -->

The most general sign is **entropy**: how unpredictable the bytes are, measured in bits per byte (0 for a file of one repeated byte, 8 for perfectly random bytes). Ordinary code and text compress well because they repeat themselves, so their entropy is low. Compressed or encrypted data has had its repetition removed, so it looks random:

<!-- run: for f in out/hello_pie out/hello_static out/hello_upx out/noise.bin; do printf '%s ' $f; python3 identify.py --entropy $f; done -->
```text
$ for f in out/hello_pie out/hello_static out/hello_upx out/noise.bin; do printf '%s ' $f; python3 identify.py --entropy $f; done
out/hello_pie 1.5
out/hello_static 6.1
out/hello_upx 7.9
out/noise.bin 8.0
```

The packed file is at 7.9: above any ordinary program. But so is `noise.bin` (8.0), which is just random bytes, and so is a `.zip`, a `.jpg`, or an encrypted file. **Entropy says "compressed or encrypted", not "packed".** It cannot say *what* is inside, and that is why the tool's verdict is "maybe" when entropy alone is high and "yes (UPX marker found)" when it also finds the marker:

<!-- listing: identify.py:183-197 -->
```python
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
```

**Unpacking** the stock packer is one command, because UPX can undo itself, and the result is the original file, **identical** byte for byte:

<!-- expect: upx -d -q -o out/unpacked out/hello_upx > /dev/null; cmp out/unpacked out/hello_static && echo identical; rm -f out/unpacked => identical -->

A packer written by someone who does not want you to unpack it changes the marker. `upx -d` looks for `UPX!`, so a file with those four bytes changed (to `XPU!` in the test) is no longer recognized (the message is "not packed by UPX"), though the program inside still runs:

<!-- expect: sed 's/UPX!/XPU!/g' out/hello_upx > out/broken_upx; upx -t out/broken_upx 2>&1; rm -f out/broken_upx => not packed by UPX -->

Real malware uses custom packers and modified stock ones, and unpacking those is a Part-V skill. The principle here is the one to take away: **a packed program has two parts, and the one you see (the stub) is not the one that matters.** Never run an unknown packed file to "see what it does" outside a disposable machine (Chapter 2): unpacking *is* running it.

## 3.10 The whole report

The last piece joins the stages into one report. `report()` is the function the tests call:

<!-- listing: identify.py:200-297 -->
```python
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
```

Here it is on the unstripped, stripped and packed forms of the same program:

<!-- run: python3 identify.py out/hello_pie out/hello_stripped out/hello_upx | grep -E '^out|kind|linking|symbols|packed' -->
```text
$ python3 identify.py out/hello_pie out/hello_stripped out/hello_upx | grep -E '^out|kind|linking|symbols|packed'
out/hello_pie
  kind:      PIE executable
  linking:   dynamic (interpreter /lib64/ld-linux-x86-64.so.2; needs libc.so.6)
  symbols:   not stripped (.symtab present)
  packed:    no
out/hello_stripped
  kind:      PIE executable
  linking:   dynamic (interpreter /lib64/ld-linux-x86-64.so.2; needs libc.so.6)
  symbols:   stripped (no .symtab)
  packed:    no
out/hello_upx
  kind:      executable (fixed address)
  linking:   static (no interpreter, no dynamic section)
  packed:    yes (UPX marker found)
```

Notice how little changed between the first two (one line: the symbols) and how much between those and the third. When you start an investigation, **save this report in your notes** with the file's SHA-256 hash (`sha256sum FILE`), the date, and the tool versions (Chapter 2). The hash is how you will know, next week, that the file on the screen is still the file you analyzed.

## 3.11 Guided exercises

1. **A lying name.** `out/notes.txt` is not a text file. Run `identify.py` on it, then say what a user who double-clicked it would have got. Which three facts in the report would you write in your notes first?
2. **Size is not content.** `hello_pie` and `hello_static` come from the same source. Explain, from the headers alone (no disassembly), why one is more than fifty times larger.
3. **Three unnamed files.** `out/mystery_a`, `out/mystery_b` and `out/mystery_c` are copies of three files you have already met. Using only `identify.py` and `readelf`, say what each one is, and for each say which line of the report made you sure.
4. **Extend the tool.** Make `identify.py` print the **entry point** for an ELF file (`e_entry`) and the number of sections. Compare with `readelf -h`.
5. **Break the unpacker.** Change the UPX magic number in `hello_upx` as in §3.9. Run `upx -t` and `identify.py` on the result. What does each tool say? Why can `identify.py` still tell it is a packed file, and what would you have to do to hide it from the tool?

## 3.12 Independent challenge

`out/invoice.pdf` arrived in an email. **Do not open it with a PDF viewer.** Write an investigation report (use the shape of §3.10) that answers: what is it really; for which processor; how was it built (compiler, linking); is it packed, and with what; what is the size of the *original* program once you unpack it; and, from the unpacked file's `strings`, what do you think the program does? Do not run it.

The solution is in `book_002/exercises/solutions/ch03/`; the check script re-derives each answer.

## 3.13 Documentation exercise

1. In `man 5 elf` find the definition of `e_ident[EI_CLASS]` and `e_ident[EI_DATA]`. Which byte values mean 64-bit and little-endian? Check them against the `xxd` dump of §3.1.
2. In `/usr/include/elf.h` find the number for `EM_RISCV` and the flag `DF_1_PIE`. Check both against `readelf`'s output for `out/tiny_riscv` and `out/hello_pie`.
3. In Microsoft's PE format document find the value of the subsystem for **EFI application** and the **Characteristics** bit for a DLL. Check them against the values the tool prints for `hello.exe` (subsystem 3, console).

## 3.14 Summary

- **Identify from the bytes.** A name is a claim; a magic number, then the fields after it, are evidence. Always get a second opinion from another tool.
- **ELF:** header (class, endianness, type, machine, entry), program headers (segments: what the loader does), section headers (names for the pieces: what tools use). `INTERP` means dynamic; no `INTERP` and no `DYNAMIC` means static. `ET_DYN` is a PIE program *or* a shared library: the `DF_1_PIE` flag decides.
- **Stripped** means no `.symtab` (and often no debug sections); the dynamic symbols stay. `.comment` and the build id survive stripping.
- **PE:** `MZ`, `e_lfanew` at `0x3c`, `PE\0\0`, the COFF header, the optional header (PE32 or PE32+, subsystem, data directories), sections. Data directory 14 non-empty means managed .NET code.
- "32-bit" is ambiguous: say whether you mean the file format, the address size, or the registers.
- **Packed:** no section headers, the packer's marker, high entropy; high entropy alone only says compressed or encrypted. Unpacking is running; do it in the disposable machine.
- Keep your notes: the hash, the report, the tool versions.

## 3.15 What to carry forward

Chapter 4 reads the machine code of a program that Chapter 3 has already identified. Chapter 5 imports the same files into Ghidra, which does most of this chapter's work by itself on import: now you know what it is reading when it says "x86:LE:64:default" and "ELF". Chapter 14 and Chapter 15 return to ELF and PE in detail.

*Checked:* every output in this chapter is pinned to the programs in this directory by `make prose`; the tool and the samples are tested by `make test` (`check_identify.py`, the solutions' `check_ch03.py`). The pinned outputs were produced on Ubuntu 26.04 with GCC 15.2.0, UPX 4.2.4, binutils 2.46, LLVM 21.1.8 and Python 3.14.4; other toolchains give different sizes and addresses, and different compiler comments. **Not tested:** a real Mach-O program, a .NET assembly, a Windows machine.
