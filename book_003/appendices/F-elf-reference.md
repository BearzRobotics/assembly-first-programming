# Appendix F — ELF Reference

The parts of the Executable and Linkable Format that a systems programmer uses to *produce* programs: the header, program and section headers, the constants a loader or linker script needs, and the commands that print them. Book 2 has the investigator's version ([Appendix F of Book 2](../../book_002/appendices/F-elf-reference.md), [Chapter 15](../../book_002/chapters/15-elf-internals/README.md)); this one is about building and loading. Official sources: *Tool Interface Standard ELF Specification 1.2* ([elf-tis-1.2.pdf](../../reference/manuals/vendor/elf-tis-1.2.pdf)), the *System V ABI, AMD64 supplement* ([x86-64-psabi-1.0.pdf](../../reference/manuals/vendor/x86-64-psabi-1.0.pdf)), `man 5 elf`, and the GNU linker manual ([ld.pdf](../../reference/manuals/gnu/ld.pdf)). Constants are evaluated from `<elf.h>` by `samples/hdrconst.py`; the readelf output is from a static program built by Zig 0.17.1 (`-target x86_64-linux-musl -O ReleaseSmall`) and a dynamic one from gcc 15.2.0. Teaching chapters: [Chapter 8](../chapters/08-executable-loading/README.md) (a loader that maps these files) and [Chapter 9](../chapters/09-dynamic-linking-and-runtime/README.md) (what the dynamic loader does).

<!-- diagrams: 1 -->

## F.1 Loader's view and linker's view

```text
   ELF header ── e_phoff ──▶ program headers (segments): what the LOADER maps
              └─ e_shoff ──▶ section headers: what the LINKER and tools use (may be absent)
   PT_LOAD  offset/filesz  ──▶ virtual address/memsz   (memsz > filesz: the rest is zero-filled, i.e. .bss)
   PT_INTERP  path of the dynamic loader      PT_DYNAMIC  the dynamic section (NEEDED, RUNPATH, relocations)
   PT_TLS     thread-local initial image       PT_GNU_STACK  flags only: is the stack executable?
   e_entry    virtual address of the first instruction (the kernel jumps here, or to the interpreter)
```

## F.2 Header facts, checked

<!-- run: sh -c 'readelf -h samples/out/hello-x86_64-linux-musl | grep -E "Class|Data:|Type:|Machine:" | sed "s/  */ /g"' -->
```text
 Class: ELF64
 Data: 2's complement, little endian
 Type: EXEC (Executable file)
 Machine: Advanced Micro Devices X86-64
```

<!-- run: python3 -I samples/hdrconst.py -x elf.h EM_X86_64 EM_AARCH64 EM_RISCV ET_EXEC ET_DYN PT_LOAD PT_DYNAMIC PT_INTERP PT_TLS PT_GNU_STACK PT_GNU_RELRO SHT_PROGBITS SHT_SYMTAB SHT_NOBITS R_X86_64_RELATIVE R_X86_64_JUMP_SLOT -->
```text
EM_X86_64 0x3e
EM_AARCH64 0xb7
EM_RISCV 0xf3
ET_EXEC 0x2
ET_DYN 0x3
PT_LOAD 0x1
PT_DYNAMIC 0x2
PT_INTERP 0x3
PT_TLS 0x7
PT_GNU_STACK 0x6474e551
PT_GNU_RELRO 0x6474e552
SHT_PROGBITS 0x1
SHT_SYMTAB 0x2
SHT_NOBITS 0x8
R_X86_64_RELATIVE 0x8
R_X86_64_JUMP_SLOT 0x7
```

The segment types the Zig static program has (its `readelf -l` types, in order), and the three a gcc dynamic program adds:

<!-- run: sh -c 'readelf -lW samples/out/hello-x86_64-linux-musl | awk "/^  (PHDR|LOAD|TLS|GNU_)/ {print \$1}" | tr "\n" " "; echo; readelf -lW samples/out/layout-c | awk "/^  (INTERP|DYNAMIC|GNU_STACK)/ {print \$1}" | tr "\n" " "; echo' -->
```text
PHDR LOAD LOAD LOAD LOAD TLS GNU_RELRO GNU_EH_FRAME GNU_STACK 
INTERP DYNAMIC GNU_STACK 
```

| Segment flags | Meaning |
|---|---|
| `R E` | code (and read-only data in older layouts) |
| `R` | read-only data; `GNU_RELRO` marks the part made read-only after relocation |
| `RW` | data and `.bss` (`memsz` larger than `filesz`) |
| `GNU_STACK` without `E` | non-executable stack (what every program in this book has) |

## F.3 Producing ELF files

| Task | Command or setting |
|---|---|
| static, no libc (Zig) | `-target x86_64-linux-musl` or `.abi = .none` with a `_start` ([Chapter 8](../chapters/08-executable-loading/README.md)) |
| fixed load address | `exe.image_base = 0x400000; exe.pie = false;` |
| shared library with soname and version | `b.addLibrary(.{ .linkage = .dynamic, .version = .{ ... } })` → `libNAME.so.M.m.p`, soname `libNAME.so.M` |
| `-z lazy`, RUNPATH | `exe.link_z_lazy = true`, `module.addRPathSpecial("$ORIGIN/../v1")` |
| entry other than `_start` | `exe.entry = .{ .symbol_name = "reset" }` |
| linker script | `exe.setLinkerScript(b.path("link.ld"))`; sections, `ENTRY`, `. = 0x7c00`, `__bss_start` symbols |
| print everything | `readelf -hlSdr FILE`; `llvm-objdump -p`; `nm`, `objdump -d` |

## F.4 From the specification, not re-run here

Relocation processing order, symbol versioning (`.gnu.version*`), the hash tables (`DT_HASH`, `DT_GNU_HASH`), TLS models, and the auxiliary vector (`AT_PHDR`, `AT_ENTRY`, `AT_RANDOM`…) the kernel hands the loader: the auxiliary vector is demonstrated in [Chapter 8](../chapters/08-executable-loading/README.md) (`dropscan.py`); the rest is in the ABI supplement above.
