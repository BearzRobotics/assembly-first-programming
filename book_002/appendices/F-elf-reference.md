# Appendix F — ELF Reference

The Executable and Linkable Format as it appears in Linux programs and libraries: the header fields with their offsets, the program and section tables, the dynamic section, symbols, relocations, and the commands that print them. Official sources: the *Tool Interface Standard ELF Specification 1.2* ([elf-tis-1.2.pdf](../../reference/manuals/vendor/elf-tis-1.2.pdf)), the *System V ABI, AMD64 supplement* ([x86-64-psabi-1.0.pdf](../../reference/manuals/vendor/x86-64-psabi-1.0.pdf)), and `man 5 elf`. The numeric constants below are read from `/usr/include/elf.h` (Ubuntu's `libc6-dev`) by `samples/elfconst.sh`, and every output block was produced by `readelf` (binutils 2.46), `xxd` or `samples/elfdecode.py` on `samples/out/appdemo` (non-PIE, `gcc` 15.2.0) or `appdemo-pie` (the default Ubuntu build), and is re-checked by `make test`. Claims in prose that are not under a block come from the specification and are *not re-run*. The chapter that teaches this by experiment is [Chapter 15](../chapters/15-elf-internals/README.md); the runtime half (PLT, GOT, lazy binding) is [Chapter 17](../chapters/17-linking-and-runtime-resolution/README.md).

<!-- diagrams: 1 -->

## F.1 Two views of one file

```text
   file on disk                         what the loader uses          what the linker/tools use
 +----------------------+
 | ELF header (64 B)    |  e_phoff -> +---------------------+
 +----------------------+             | program header table|  segments  = the loader's view
 | program headers      | <-----------+---------------------+  (PT_LOAD maps bytes to memory)
 +----------------------+
 | .interp .note ...    |  \
 | .text  .plt          |   >  one PT_LOAD (R E)  : code
 | .rodata .eh_frame    |  /   one PT_LOAD (R)    : read-only data
 | .init_array .dynamic |  \
 | .got .got.plt .data  |   >  one PT_LOAD (RW)   : writable data (.bss: memory only)
 +----------------------+
 | .symtab .strtab      |      not loaded: only tools read these
 | .shstrtab            |
 +----------------------+
 | section header table | <-  e_shoff   sections = linker's and analyst's view (removable)
 +----------------------+
```

A running program needs only the **program headers**. The **section headers** are for linkers and tools: they can be deleted (or corrupted) and the program still runs, which is why a tool that trusts only sections can be fooled ([Chapter 15](../chapters/15-elf-internals/README.md), [Chapter 27](../chapters/27-difficult-samples/README.md)).

## F.2 The identification bytes and the header

The first sixteen bytes (`e_ident`): the magic `7f 45 4c 46` ("\x7fELF"), then the class (1 = 32-bit, 2 = 64-bit), the data encoding (1 = little-endian), the version (1), the OS ABI (0 = System V).

<!-- run: xxd -l 16 samples/out/appdemo -->
```text
00000000: 7f45 4c46 0201 0100 0000 0000 0000 0000  .ELF............
```

The 64-byte header, decoded by hand with Python's `struct` (the offsets are the ones in the table below; the program checks them against the sizes the file declares itself):

<!-- run: python3 -I samples/elfdecode.py samples/out/appdemo -->
```text
Elf64_Ehdr size 64 (e_ehsize = 64 )
e_ident b'\x7fELF' class 2 data 1 version 1 osabi 0
e_type       at offset 16  = 2
e_machine    at offset 18  = 62
e_entry      at offset 24  = 0x401070
e_phoff      at offset 32  = 0x40
e_shoff      at offset 40  = 0x37f8
e_phentsize  at offset 54  = 56
e_phnum      at offset 56  = 14
e_shentsize  at offset 58  = 64
e_shnum      at offset 60  = 30
e_shstrndx   at offset 62  = 29
Elf64_Phdr size 56 (e_phentsize = 56 )
Elf64_Shdr size 64 (e_shentsize = 64 )
Elf64_Sym size 24  Elf64_Rela size 24
first .rela.plt entry: r_offset 0x404000 r_info 0x200000007 = symbol 2 type 7 addend 0
```

| Field | Offset | Size | Meaning (values from `elf.h`) |
|---|---|---|---|
| `e_ident` | 0 | 16 | magic, class, data, version, OS ABI, padding |
| `e_type` | 16 | 2 | file type: see below |
| `e_machine` | 18 | 2 | architecture: see below |
| `e_version` | 20 | 4 | 1 |
| `e_entry` | 24 | 8 | virtual address of the first instruction (`_start`, not `main`) |
| `e_phoff`, `e_shoff` | 32, 40 | 8, 8 | file offsets of the program and section header tables |
| `e_flags` | 48 | 4 | architecture-specific (RISC-V, ARM use it; x86-64 does not) |
| `e_ehsize`, `e_phentsize`, `e_phnum`, `e_shentsize`, `e_shnum`, `e_shstrndx` | 52, 54, 56, 58, 60, 62 | 2 each | header size (64), entry size and count of each table; index of the section-name string table |

<!-- run: samples/elfconst.sh 'ET_(NONE|REL|EXEC|DYN|CORE)' -->
```text
ET_NONE                = 0
ET_REL                 = 1
ET_EXEC                = 2
ET_DYN                 = 3
ET_CORE                = 4
```

Note `ET_DYN`: both shared libraries **and position-independent executables** are `ET_DYN`; `file` tells the two apart by whether there is an interpreter and an entry point. Machines of interest:

<!-- run: samples/elfconst.sh 'EM_(386|ARM|AVR|MIPS|X86_64|AARCH64|RISCV)' -->
```text
EM_386                 = 3
EM_MIPS                = 8
EM_ARM                 = 40
EM_X86_64              = 62
EM_AVR                 = 83
EM_AARCH64             = 183
EM_RISCV               = 243
```

The same header as `readelf` prints it:

<!-- run: readelf -hW samples/out/appdemo | grep -E 'Class|Data:|Type:|Machine:|Entry point|Number of (program|section) headers' -->
```text
  Class:                             ELF64
  Data:                              2's complement, little endian
  Type:                              EXEC (Executable file)
  Machine:                           Advanced Micro Devices X86-64
  Entry point address:               0x401070
  Number of program headers:         14
  Number of section headers:         30
```

## F.3 Program headers (segments)

Each 56-byte entry: `p_type` (0), `p_flags` (4), `p_offset` (8), `p_vaddr` (16), `p_paddr` (24), `p_filesz` (32), `p_memsz` (40), `p_align` (48). A `PT_LOAD` entry says "map `p_filesz` bytes from `p_offset` at `p_vaddr` with `p_flags` permissions; zero-fill up to `p_memsz`" (that gap is `.bss`).

<!-- run: samples/elfconst.sh 'PT_(NULL|LOAD|DYNAMIC|INTERP|NOTE|PHDR|TLS|GNU_EH_FRAME|GNU_STACK|GNU_RELRO|GNU_PROPERTY)' -->
```text
PT_NULL                = 0
PT_LOAD                = 1
PT_DYNAMIC             = 2
PT_INTERP              = 3
PT_NOTE                = 4
PT_PHDR                = 6
PT_TLS                 = 7
PT_GNU_EH_FRAME        = 0x6474e550
PT_GNU_STACK           = 0x6474e551
PT_GNU_RELRO           = 0x6474e552
PT_GNU_PROPERTY        = 0x6474e553
```

The segments of the sample (type and permissions only; the addresses are in `readelf -l`). Four loads: a read-only start (headers, notes, dynamic symbol tables), the code (`R E`), read-only data, and the writable data (`RW`); `GNU_STACK` with `RW` and no `E` means a non-executable stack; `GNU_RELRO` marks what the dynamic linker makes read-only after relocation:

<!-- run: readelf -lW samples/out/appdemo | awk '/^  (PHDR|INTERP|LOAD|DYNAMIC|NOTE|TLS|GNU_[A-Z_]+) /{f=""; for(i=7;i<NF;i++) f=f (i>7?" ":"") $i; printf "%-14s %s\n",$1,f}' -->
```text
PHDR           R
INTERP         R
LOAD           R
LOAD           R E
LOAD           R
LOAD           RW
DYNAMIC        RW
NOTE           R
NOTE           R
NOTE           R
GNU_PROPERTY   R
GNU_EH_FRAME   R
GNU_STACK      RW
GNU_RELRO      R
```

## F.4 Sections

Each 64-byte entry: `sh_name` (0, an offset into `.shstrtab`), `sh_type` (4), `sh_flags` (8), `sh_addr` (16), `sh_offset` (24), `sh_size` (32), `sh_link` (40), `sh_info` (44), `sh_addralign` (48), `sh_entsize` (56). The flags: `A` allocated (in memory), `W` writable, `X` executable, plus `M`, `S`, `T` (merge, strings, thread-local).

<!-- run: samples/elfconst.sh 'SHT_(NULL|PROGBITS|SYMTAB|STRTAB|RELA|HASH|DYNAMIC|NOTE|NOBITS|REL|DYNSYM|INIT_ARRAY|FINI_ARRAY|GNU_HASH|GNU_verneed|GNU_versym)' -->
```text
SHT_NULL               = 0
SHT_PROGBITS           = 1
SHT_SYMTAB             = 2
SHT_STRTAB             = 3
SHT_RELA               = 4
SHT_HASH               = 5
SHT_DYNAMIC            = 6
SHT_NOTE               = 7
SHT_NOBITS             = 8
SHT_REL                = 9
SHT_DYNSYM             = 11
SHT_INIT_ARRAY         = 14
SHT_FINI_ARRAY         = 15
SHT_GNU_HASH           = 0x6ffffff6
SHT_GNU_verneed        = 0x6ffffffe
SHT_GNU_versym         = 0x6fffffff
```

The sections of the sample, in file order:

<!-- run: readelf -SW samples/out/appdemo | sed -n 's/^ *\[ *[1-9][0-9]*\] //p' | awk '{printf "%-20s %s\n",$1,$2}' -->
```text
.note.gnu.build-id   NOTE
.interp              PROGBITS
.gnu.hash            GNU_HASH
.dynsym              DYNSYM
.dynstr              STRTAB
.gnu.version         VERSYM
.gnu.version_r       VERNEED
.rela.dyn            RELA
.rela.plt            RELA
.init                PROGBITS
.plt                 PROGBITS
.text                PROGBITS
.fini                PROGBITS
.rodata              PROGBITS
.eh_frame_hdr        PROGBITS
.eh_frame            PROGBITS
.note.gnu.property   NOTE
.note.ABI-tag        NOTE
.init_array          INIT_ARRAY
.fini_array          FINI_ARRAY
.dynamic             DYNAMIC
.got                 PROGBITS
.got.plt             PROGBITS
.data                PROGBITS
.bss                 NOBITS
.comment             PROGBITS
.symtab              SYMTAB
.strtab              STRTAB
.shstrtab            STRTAB
```

| Section | Holds |
|---|---|
| `.text`, `.init`, `.fini`, `.plt` | code: the program, start/stop code, the call trampolines |
| `.rodata` | constants and string literals (and jump tables) |
| `.data`, `.bss` | initialized writable data; zero-initialized data (takes no file space) |
| `.interp` | the path of the dynamic linker (`/lib64/ld-linux-x86-64.so.2`) |
| `.dynsym`, `.dynstr`, `.gnu.hash`, `.gnu.version*` | the symbols the dynamic linker needs, their names, a lookup table, versions |
| `.rela.dyn`, `.rela.plt` | relocations: fixups at load time; the PLT's per-function slots |
| `.got`, `.got.plt` | the global offset table: addresses filled in at run time |
| `.dynamic` | tag/value pairs for the loader (F.5) |
| `.init_array`, `.fini_array` | arrays of constructor and destructor function pointers |
| `.eh_frame`, `.eh_frame_hdr` | stack-unwinding data (also useful to find function boundaries) |
| `.note.*` | build ID, ABI tag, CET/property bits |
| `.symtab`, `.strtab` | the full symbol table and its names: **removed by `strip`** |
| `.comment` | the compiler's version string |
| `.shstrtab` | the section names |

What `strip -s` removes (the stripped build keeps `.dynsym`, because the loader needs it):

<!-- run: echo "appdemo:          $(readelf -SW samples/out/appdemo | grep -c ' \.symtab ') .symtab section(s)"; echo "appdemo-stripped: $(readelf -SW samples/out/appdemo-stripped | grep -c ' \.symtab ') .symtab section(s), $(readelf -SW samples/out/appdemo-stripped | grep -c ' \.dynsym ') .dynsym" -->
```text
appdemo:          1 .symtab section(s)
appdemo-stripped: 0 .symtab section(s), 1 .dynsym
```

## F.5 The dynamic section

`.dynamic` is an array of 16-byte (tag, value) entries read by the dynamic linker. The tags you meet most:

<!-- run: samples/elfconst.sh 'DT_(NULL|NEEDED|PLTRELSZ|PLTGOT|HASH|GNU_HASH|STRTAB|SYMTAB|RELA|RELASZ|JMPREL|INIT|FINI|SONAME|RPATH|RUNPATH|BIND_NOW|FLAGS|FLAGS_1|INIT_ARRAY)' -->
```text
DT_NULL                = 0
DT_NEEDED              = 1
DT_PLTRELSZ            = 2
DT_PLTGOT              = 3
DT_HASH                = 4
DT_STRTAB              = 5
DT_SYMTAB              = 6
DT_RELA                = 7
DT_RELASZ              = 8
DT_INIT                = 12
DT_FINI                = 13
DT_SONAME              = 14
DT_RPATH               = 15
DT_JMPREL              = 23
DT_BIND_NOW            = 24
DT_INIT_ARRAY          = 25
DT_RUNPATH             = 29
DT_FLAGS               = 30
DT_GNU_HASH            = 0x6ffffef5
DT_FLAGS_1             = 0x6ffffffb
```

`NEEDED` names a library the program needs; `RPATH`/`RUNPATH` add search directories; `FLAGS = BIND_NOW` (or `FLAGS_1 = NOW`) turns off lazy binding. The default Ubuntu build, `appdemo-pie`, asks for exactly one library and for immediate binding:

<!-- run: readelf -dW samples/out/appdemo-pie | grep -E 'NEEDED|FLAGS' -->
```text
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
 0x000000000000001e (FLAGS)              BIND_NOW
 0x000000006ffffffb (FLAGS_1)            Flags: NOW PIE
```

## F.6 Symbols and relocations

A symbol is 24 bytes: `st_name` (0, a string-table offset), `st_info` (4: binding in the high nibble, type in the low), `st_other` (5: visibility), `st_shndx` (6: the section, or `UND` for an imported name), `st_value` (8), `st_size` (16). Bindings: `LOCAL`, `GLOBAL`, `WEAK`. Types: `NOTYPE`, `OBJECT`, `FUNC`, `SECTION`, `FILE`, `TLS`, `IFUNC`. `nm` prints the same table with a one-letter code (`T`/`t` text global/local, `D`/`d` data, `B`/`b` bss, `R`/`r` read-only, `U` undefined, `W`/`w` weak). In a stripped file there is no `.symtab`, so the only names are the dynamic ones: the imports and any exports.

A relocation (`Elf64_Rela`) is 24 bytes: `r_offset` (0, where to patch), `r_info` (8, the symbol index in the high 32 bits and the type in the low 32), `r_addend` (16). The types of x86-64 that matter, by number:

<!-- run: samples/elfconst.sh 'R_X86_64_(NONE|64|PC32|GOT32|PLT32|COPY|GLOB_DAT|JUMP_SLOT|RELATIVE|GOTPCREL|DTPMOD64|TPOFF64|IRELATIVE)' -->
```text
R_X86_64_NONE          = 0
R_X86_64_64            = 1
R_X86_64_PC32          = 2
R_X86_64_GOT32         = 3
R_X86_64_PLT32         = 4
R_X86_64_COPY          = 5
R_X86_64_GLOB_DAT      = 6
R_X86_64_JUMP_SLOT     = 7
R_X86_64_RELATIVE      = 8
R_X86_64_GOTPCREL      = 9
R_X86_64_DTPMOD64      = 16
R_X86_64_TPOFF64       = 18
R_X86_64_IRELATIVE     = 37
```

`JUMP_SLOT` fills a PLT slot (a function import); `GLOB_DAT` fills a GOT slot (an imported function address or variable); `RELATIVE` adds the load base to a pointer inside the file (this is what a PIE has most of); `IRELATIVE` calls a resolver function that picks an implementation (the C library's CPU-specific `memcpy`); `COPY` copies an imported variable into the program's own data. The sample's imports, as `readelf -r` lists them:

<!-- run: readelf -rW samples/out/appdemo | awk '/R_X86_64/{printf "%-18s %s\n",$3,$5}' -->
```text
R_X86_64_GLOB_DAT  __libc_start_main@GLIBC_2.34
R_X86_64_GLOB_DAT  __gmon_start__
R_X86_64_JUMP_SLOT strcmp@GLIBC_2.2.5
R_X86_64_JUMP_SLOT malloc@GLIBC_2.2.5
R_X86_64_JUMP_SLOT realloc@GLIBC_2.2.5
R_X86_64_JUMP_SLOT __printf_chk@GLIBC_2.3.4
```

## F.7 Which command for which question

| Question | Command |
|---|---|
| What kind of file is it? | `file F`; `readelf -h F` |
| What will the loader map, and where? | `readelf -lW F` |
| What sections does it have? | `readelf -SW F` |
| Which libraries does it need? | `readelf -d F \| grep NEEDED`; `ldd F` (**runs the program's loader: do not use `ldd` on untrusted files**) |
| Which functions does it import? | `nm -D --undefined-only F`; `readelf -r F` |
| Which functions does it export or define? | `nm -D --defined-only F`; `nm F` (if not stripped) |
| Disassemble the code | `objdump -d -M intel F`; one function: `--disassemble=NAME` |
| Dump a section's bytes | `objdump -s -j .rodata F` |
| Strings | `strings -a F`; `strings -t x F` (with file offsets) |
| Compiler and build ID | `readelf -p .comment F`; `readelf -n F` |
| Rewrite the interpreter or search path | `patchelf --print-interpreter F`, `--set-rpath` (changes the file: work on a copy) |
