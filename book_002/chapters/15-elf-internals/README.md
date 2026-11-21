# Chapter 15 — ELF Internals

<!-- Generated: edit README.tmpl.md and run `python3 fill_blocks.py`. -->

**Prerequisites:** [Book 2, Chapter 3](../03-identifying-an-executable/README.md) (identifying a file, `readelf -h`), [Chapter 4](../04-reading-disassembly/README.md) (the PLT and GOT as seen in a disassembly), [Chapter 8](../08-static-analysis/README.md) (`nm`, imports, Ghidra's importer) and, from Book 1, [Chapter 24 (Linking)](../../../book_001/chapters/24-linking/README.md), which built an ELF file by hand with `ld`. You need `readelf`, `objdump`, `nm`, `file`, `xxd`, `gdb` and Python 3. [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md) installs them.

**By the end of this chapter you can:**
- Say what an ELF file is for each of its two readers: the **linker** (sections) and the **loader** (segments), and which one needs which table.
- Read the **ELF header**, the **program headers**, the **section headers**, the **symbol tables**, the **relocations** and the **dynamic section** of a file, with `readelf` and with a parser you can write yourself in 150 lines.
- Explain why a file with no section headers still runs, and why a stripped file still has names.
- Name the relocation types you will meet on x86-64 (`RELATIVE`, `GLOB_DAT`, `JUMP_SLOT`, `COPY`, `64`) and say what each one patches.
- Tell an executable, a PIE, a static executable, a static PIE, a shared object and an object file apart by their headers, not by their file names.
- Work out the interface of an unknown shared object (its name, its dependencies, its exports and their versions) from the file alone.

<!-- diagrams: 5 -->

## 15.1 One file, two readers

In Chapter 3 you identified a file by its first bytes. Now we open it. An ELF file ([the specification](https://refspecs.linuxfoundation.org/elf/elf.pdf), the System V ABI's x86-64 supplement, and the manual page `elf(5)` are the official sources) is a container with **two tables of contents**, because two different programs read it for two different reasons:

```text
        what the LINKER sees                          what the LOADER sees
        (linking view)                                (execution view)

   ┌─────────────────────────┐                  ┌─────────────────────────┐
   │ ELF header              │                  │ ELF header              │
   ├─────────────────────────┤                  ├─────────────────────────┤
   │ Program header table    │ (optional)       │ Program header table    │  <- the loader starts here
   ├─────────────────────────┤                  ├─────────────────────────┤
   │ .text    section        │                  │                         │
   │ .rodata  section        │                  │  segment 1 (code)       │
   │ .data    section        │                  │  segment 2 (read-only)  │
   │ .bss     section        │                  │  segment 3 (data, bss)  │
   │ .symtab, .strtab ...    │                  │                         │
   ├─────────────────────────┤                  ├─────────────────────────┤
   │ Section header table    │  <- the linker   │ Section header table    │ (optional)
   └─────────────────────────┘     starts here  └─────────────────────────┘
```

The **same bytes** are covered by both tables. A **section** is a unit the linker can move, merge and relocate (`.text`, `.rodata`, `.symtab`). A **segment** is a run of bytes the kernel and the dynamic loader map into memory with one set of permissions. The header table that a tool needs tells you what the tool is for: `ld` reads sections; the kernel's `execve` reads the ELF header and the program headers and never looks at a section. We will prove that last sentence in §15.4.

The lab is [`samples/elfdemo.c`](samples/elfdemo.c) and a small shared library, [`samples/libgreet.c`](samples/libgreet.c). Both are tiny, and their source is deliberately short enough to read now: the chapter is about the *file*, not about what the code does.

<!-- listing: samples/elfdemo.c:1-23 -->
```c
/* elfdemo: the program Chapter 15 takes apart. It uses one function and one variable of libgreet. */
#include <stdio.h>
#include <string.h>

extern int greet(const char *name);
extern int greet_count;
extern const char *greet_banner;

int table[4] = {10, 20, 30, 40};     /* initialized data: .data */
const char motd[] = "elf demo";      /* constant data: .rodata */
char scratch[256];                   /* zero-initialized data: .bss */
int *tp = &table[2];                 /* data that holds an address: needs a relocation in a PIE */

static int square(int x) { return x * x; }
int cube(int x) { return x * square(x); }

int main(void) {
    strcpy(scratch, motd);
    printf("%s: %s, cube(3) = %d, *tp = %d\n", scratch, greet_banner, cube(3), *tp);
    int n = greet("reader");
    printf("greet returned %d, greet_count is %d\n", n, greet_count);
    return 0;
}
```

The Makefile builds the program six ways (compiler: GCC 15.2.0, binutils 2.46):

| File | How it was made | Section |
|---|---|---|
| `out/elfdemo` | `gcc -O1`, Ubuntu's defaults (PIE) and `-Wl,-rpath,'$ORIGIN'`, linked against `libgreet.so` | the main specimen |
| `out/elfdemo_nopie` | the same with `-no-pie`: fixed addresses, easier to read | 15.3, 15.5 |
| `out/elfdemo_static` | `-static`, with `libgreet.c` compiled in | 15.8 |
| `out/elfdemo_staticpie` | `-static-pie` | 15.8 |
| `out/elfdemo_stripped` | `strip` of the PIE | 15.5 |
| `out/elfdemo_nosections` | the stripped PIE with its section header table zeroed by [`strip_sections.py`](strip_sections.py) | 15.4 |

Run the program first, so you know what it prints:

<!-- run: ./out/elfdemo -->
```console
$ ./out/elfdemo
elf demo: libgreet 1, cube(3) = 27, *tp = 30
hello, reader (304)
greet returned 101, greet_count is 101
```

## 15.2 The ELF header

Every ELF file starts with the same 64 bytes. The first sixteen are the identification:

<!-- run: xxd -l 16 out/elfdemo -->
```console
$ xxd -l 16 out/elfdemo
00000000: 7f45 4c46 0201 0100 0000 0000 0000 0000  .ELF............
```

`7f 45 4c 46` is the magic, `\x7fELF`. Then `02` is the **class** (2 = 64-bit), `01` the **data encoding** (1 = little endian), `01` the ELF version, and `00` the OS ABI (0 = System V). The rest of the header gives the file's type, the machine, the entry point, and *where the two tables are*. [`elfparse.py`](elfparse.py) is a reader written with Python's `struct` module and nothing else (about 150 lines: read it, it is the shortest way to learn the format), and `readelf -h` is the reference we compare it against:

<!-- run: python3 elfparse.py out/elfdemo header -->
```console
$ python3 elfparse.py out/elfdemo header
type DYN  machine 0x3e  entry 0x1080
program headers: 14 at 64, 56 bytes each
section headers: 31 at 14256, 64 bytes each; names in section 30
```
<!-- run: readelf -hW out/elfdemo | grep -E 'Type|Machine|Entry|program headers|section headers|string table' -->
```console
$ readelf -hW out/elfdemo | grep -E 'Type|Machine|Entry|program headers|section headers|string table'
  Type:                              DYN (Position-Independent Executable file)
  Machine:                           Advanced Micro Devices X86-64
  Entry point address:               0x1080
  Start of program headers:          64 (bytes into file)
  Start of section headers:          14256 (bytes into file)
  Size of program headers:           56 (bytes)
  Number of program headers:         14
  Size of section headers:           64 (bytes)
  Number of section headers:         31
  Section header string table index: 30
```

The fields that matter to a reverse engineer:

- **`e_type`**: `ET_EXEC` (2) is an executable at fixed addresses; `ET_DYN` (3) is a shared object *or a position-independent executable*; `ET_REL` (1) is an object file that has not been linked; `ET_CORE` (4) is a core dump. The PIE is `DYN` in the table above and `readelf` adds the words "Position-Independent Executable" by a rule we meet in §15.8.
- **`e_machine`**: `0x3e` is x86-64. A Chapter 3 habit: if this is not the architecture you expected, stop here.
- **`e_entry`**: the address of the first instruction the process runs (relative to the load base for a PIE). It is **not `main`**:

<!-- run: nm out/elfdemo | grep -E ' (_start|main)$' -->
```console
$ nm out/elfdemo | grep -E ' (_start|main)$'
0000000000001176 T main
0000000000001080 T _start
```

`_start` (`0x1080`) is the entry point and `main` is at `0x1176`. Chapter 4 (§4.10) showed `_start` handing `main` to `__libc_start_main`; the dynamic loader runs first and only then jumps to `e_entry`.
- **`e_phoff`, `e_phnum`** and **`e_shoff`, `e_shnum`, `e_shstrndx`**: where the program header table and the section header table are, how many entries each has, and which section holds the section names. The sizes of the entries (56 and 64 bytes) are in the header too: they are constants of the 64-bit format.

A reading rule: **the header is data, not truth.** A hostile or damaged file can say anything in these fields, and tools disagree about what to do with a lie. `readelf` and Ghidra both parse the same field and may reach different results on a malformed file (the chapter on difficult samples returns to this).

## 15.3 Program headers: what the loader maps

The program header table is an array of 56-byte entries. Each describes one **segment**. The one that does the real work is `PT_LOAD`: "map `p_filesz` bytes from file offset `p_offset` at virtual address `p_vaddr`, with the permissions in `p_flags`; if `p_memsz` is bigger than `p_filesz`, fill the rest with zeros". Here is the non-PIE build, whose addresses are fixed:

<!-- run: python3 elfparse.py out/elfdemo_nopie phdrs -->
```console
$ python3 elfparse.py out/elfdemo_nopie phdrs
PHDR           off 0x00040  va 0x400040  filesz 0x00310  memsz 0x00310  R
INTERP         off 0x00374  va 0x400374  filesz 0x0001c  memsz 0x0001c  R
LOAD           off 0x00000  va 0x400000  filesz 0x005b8  memsz 0x005b8  R
LOAD           off 0x01000  va 0x401000  filesz 0x001fd  memsz 0x001fd  R E
LOAD           off 0x02000  va 0x402000  filesz 0x001a0  memsz 0x001a0  R
LOAD           off 0x02dd8  va 0x403dd8  filesz 0x00260  memsz 0x00388  RW
DYNAMIC        off 0x02de8  va 0x403de8  filesz 0x001f0  memsz 0x001f0  RW
NOTE           off 0x00350  va 0x400350  filesz 0x00024  memsz 0x00024  R
NOTE           off 0x02150  va 0x402150  filesz 0x00030  memsz 0x00030  R
NOTE           off 0x02180  va 0x402180  filesz 0x00020  memsz 0x00020  R
GNU_PROPERTY   off 0x02150  va 0x402150  filesz 0x00030  memsz 0x00030  R
GNU_EH_FRAME   off 0x02064  va 0x402064  filesz 0x0003c  memsz 0x0003c  R
GNU_STACK      off 0x00000  va 0x00000  filesz 0x00000  memsz 0x00000  RW
GNU_RELRO      off 0x02dd8  va 0x403dd8  filesz 0x00228  memsz 0x00228  R
```

(The columns are the offset in the file, the virtual address, the sizes in the file and in memory, and the permissions.) Read it as a map of the process:

```text
   file (out/elfdemo_nopie)                        process memory
   offset                                          address
   0x0000 ┌─────────────────────┐                 0x400000 ┌─────────────────────┐
          │ headers, .interp,   │  ── LOAD R ───>          │ headers .interp     │ read only
          │ .dynsym, .rela...   │                          │ .dynsym .rela.*     │
   0x1000 ├─────────────────────┤                 0x401000 ├─────────────────────┤
          │ .init .plt .text    │  ── LOAD R E ─>          │ code                │ read + execute
          │ .fini               │                          │                     │
   0x2000 ├─────────────────────┤                 0x402000 ├─────────────────────┤
          │ .rodata .eh_frame   │  ── LOAD R ───>          │ constants, unwind   │ read only
          │                     │                          │                     │
   0x2dd8 ├─────────────────────┤                 0x403dd8 ├─────────────────────┤
          │ .init_array         │  ── LOAD RW ──>          │ .init_array .got    │ read + write
          │ .dynamic .got .data │     filesz 0x260         │ .data               │
          └─────────────────────┘                          │ .bss (zero-filled)  │ memsz 0x388
                                                           └─────────────────────┘
```

Four `LOAD` segments: read-only headers and dynamic-linking tables; code; read-only data; and the one writable segment, whose `memsz` (`0x388`) is bigger than its `filesz` (`0x260`). The difference, `0x128` = 296 bytes, is **`.bss`**: it is not stored in the file at all, the loader just zero-fills it. That is why a program with a 100 MB zeroed array has a small file. In `elfdemo` it is the 256-byte `scratch` buffer and the other zero-initialized variables.

The permissions are the loader's security policy: **no segment is both writable and executable** (a `W^X` build; an old toolchain or a packed program might break this rule, and that is a finding worth writing down). The other program headers in the PIE:

<!-- run: readelf -lW out/elfdemo | grep -E '^  (PHDR|INTERP|DYNAMIC|NOTE|GNU_[A-Z_]+) |Requesting'| cut -c1-110 -->
```console
$ readelf -lW out/elfdemo | grep -E '^  (PHDR|INTERP|DYNAMIC|NOTE|GNU_[A-Z_]+) |Requesting'| cut -c1-110
  PHDR           0x000040 0x0000000000000040 0x0000000000000040 0x000310 0x000310 R   0x8
  INTERP         0x000374 0x0000000000000374 0x0000000000000374 0x00001c 0x00001c R   0x1
      [Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]
  DYNAMIC        0x002da0 0x0000000000003da0 0x0000000000003da0 0x000210 0x000210 RW  0x8
  NOTE           0x000350 0x0000000000000350 0x0000000000000350 0x000024 0x000024 R   0x4
  NOTE           0x002158 0x0000000000002158 0x0000000000002158 0x000030 0x000030 R   0x8
  NOTE           0x002188 0x0000000000002188 0x0000000000002188 0x000020 0x000020 R   0x4
  GNU_PROPERTY   0x002158 0x0000000000002158 0x0000000000002158 0x000030 0x000030 R   0x8
  GNU_EH_FRAME   0x002064 0x0000000000002064 0x0000000000002064 0x00003c 0x00003c R   0x4
  GNU_STACK      0x000000 0x0000000000000000 0x0000000000000000 0x000000 0x000000 RW  0x10
  GNU_RELRO      0x002d90 0x0000000000003d90 0x0000000000003d90 0x000270 0x000270 R   0x1
```

| Type | What it says |
|---|---|
| `PHDR` | where the program header table itself is in memory (the loader needs to find it; a dynamic loader uses it to find the executable's segments) |
| `INTERP` | **the path of the dynamic loader**, `/lib64/ld-linux-x86-64.so.2`. The kernel maps the loader first, and the loader loads the rest. A static program has no `INTERP` |
| `DYNAMIC` | where the `.dynamic` section is (§15.7): the loader's list of instructions |
| `NOTE` | build id, ABI tag, CET and other properties (`GNU_PROPERTY`) |
| `GNU_EH_FRAME` | the index of the exception unwinding tables |
| `GNU_STACK` | the **stack's permissions**: flags `RW` means a non-executable stack. If you see `RWE` here, the program asks for an executable stack: write it down |
| `GNU_RELRO` | after relocation, make this part of the data segment **read-only** again (§15.6) |

## 15.4 Section headers: what the linker needs

The section header table of this build lists 31 sections (`section headers: 31`: <!-- expect: python3 elfparse.py out/elfdemo_nopie header => section headers: 31 -->the third line of the `elfparse.py` header output). A few matter most:

<!-- run: readelf -SW out/elfdemo_nopie | grep -E '\] \.(interp|dynsym|dynstr|rela.dyn|text|rodata|init_array|dynamic|got|data|bss|symtab|strtab) ' | cut -c1-100 -->
```console
$ readelf -SW out/elfdemo_nopie | grep -E '\] \.(interp|dynsym|dynstr|rela.dyn|text|rodata|init_array|dynamic|got|data|bss|symtab|strtab) ' | cut -c1-100
  [ 2] .interp           PROGBITS        0000000000400374 000374 00001c 00   A  0   0  1
  [ 4] .dynsym           DYNSYM          00000000004003b8 0003b8 0000a8 18   A  5   1  8
  [ 5] .dynstr           STRTAB          0000000000400460 000460 000083 00   A  0   0  1
  [ 8] .rela.dyn         RELA            0000000000400528 000528 000060 18   A  4   0  8
  [13] .text             PROGBITS        0000000000401070 001070 00017e 00  AX  0   0 16
  [15] .rodata           PROGBITS        0000000000402000 002000 000061 00   A  0   0  8
  [20] .init_array       INIT_ARRAY      0000000000403dd8 002dd8 000008 08  WA  0   0  8
  [22] .dynamic          DYNAMIC         0000000000403de8 002de8 0001f0 10  WA  5   0  8
  [23] .got              PROGBITS        0000000000403fd8 002fd8 000010 08  WA  0   0  8
  [25] .data             PROGBITS        0000000000404010 003010 000028 00  WA  0   0 16
  [26] .bss              NOBITS          0000000000404040 003038 000120 00  WA  0   0 32
  [28] .symtab           SYMTAB          0000000000000000 003060 0003f0 18     29  18  8
  [29] .strtab           STRTAB          0000000000000000 003450 0001e5 00      0   0  1
```

`Flg`: `A` the section is in memory, `W` writable, `X` executable. `.bss` has type `NOBITS`: it occupies no bytes in the file. Notice that the sections are **finer** than the segments: the writable segment contains `.init_array`, `.dynamic`, `.got`, `.data` and `.bss`, five sections the linker kept separate for its own reasons. `readelf -l` prints the mapping:

<!-- run: readelf -lW out/elfdemo_nopie | sed -n '/Section to Segment/,$p' -->
```console
$ readelf -lW out/elfdemo_nopie | sed -n '/Section to Segment/,$p'
 Section to Segment mapping:
  Segment Sections...
   00
   01     .interp
   02     .note.gnu.build-id .interp .gnu.hash .dynsym .dynstr .gnu.version .gnu.version_r .rela.dyn .rela.plt
   03     .init .plt .plt.sec .text .fini
   04     .rodata .eh_frame_hdr .eh_frame .note.gnu.property .note.ABI-tag
   05     .init_array .fini_array .dynamic .got .got.plt .data .bss
   06     .dynamic
   07     .note.gnu.build-id
   08     .note.gnu.property
   09     .note.ABI-tag
   10     .note.gnu.property
   11     .eh_frame_hdr
   12
   13     .init_array .fini_array .dynamic .got
```

(The numbers are the segments' positions in the table of §15.3: 02 is the read-only data, 03 the code, 04 the writable segment.)

Some sections are **for the loader** (`.interp`, `.dynsym`, `.dynstr`, `.rela.*`, `.dynamic`, `.got`, `.init_array`): they are inside a `LOAD` segment. Others are **only for tools** and are in no segment at all: `.symtab`, `.strtab`, `.shstrtab`, `.comment`, and the debug sections when there are any. Those are the ones `strip` deletes.

### Lab: a program with no section headers

[`strip_sections.py`](strip_sections.py) copies a file and writes zero into four header fields: `e_shoff`, `e_shentsize`, `e_shnum` and `e_shstrndx`. It changes nothing else, not one byte of any segment.

<!-- run: ./out/elfdemo_nosections -->
```console
$ ./out/elfdemo_nosections
elf demo: libgreet 1, cube(3) = 27, *tp = 30
hello, reader (304)
greet returned 101, greet_count is 101
```

It runs, because the kernel and the loader never read sections. Which tools still work?

<!-- run: readelf -S out/elfdemo_nosections -->
```console
$ readelf -S out/elfdemo_nosections
There are no sections in this file.
```
<!-- run: nm -D out/elfdemo_nosections | grep -E ' (U greet|U __printf_chk|w __gmon_start__)$' -->
```console
$ nm -D out/elfdemo_nosections | grep -E ' (U greet|U __printf_chk|w __gmon_start__)$'
                 w __gmon_start__
                 U greet
```
<!-- run: objdump -d out/elfdemo_nosections -->
```console
$ objdump -d out/elfdemo_nosections
out/elfdemo_nosections:     file format elf64-x86-64
```

`readelf -S` says there is nothing. `nm -D` still lists the dynamic symbols, because it finds the dynamic symbol table through the `DYNAMIC` segment, as the loader does (so does `elfparse.py`: its `dynsym` command never looks at a section). `objdump -d` prints **no code at all**: it disassembles *sections*, and there are none, even though the machine code is right there in an executable segment. To read that code you tell the tool where it is: `objdump -D -b binary -m i386:x86-64 --start-address=...`, or open it in Ghidra, which falls back on segments. A real consequence: some packers and malware zero or corrupt the section headers precisely because it blinds `objdump -d` and a handful of other tools, and costs the program nothing. **A tool that needs sections tells you less than the loader knows.** Always compare what a file *claims* in its sections with what its segments *do*.

## 15.5 Symbols: two tables and a lot of names

ELF has two symbol tables, for two purposes:

| Table | Section | In a segment? | Who uses it | Removed by `strip`? |
|---|---|---|---|---|
| `.symtab` | `SYMTAB`, names in `.strtab` | **no** | the linker, debuggers, `nm`, Ghidra | **yes** |
| `.dynsym` | `DYNSYM`, names in `.dynstr` | **yes** | the dynamic loader, at run time | **no**: the program would stop working |

Each entry (24 bytes) has a name, a **value** (an address), a **size**, a **type** (`NOTYPE`, `OBJECT` for data, `FUNC` for code, `SECTION`, `FILE`, `TLS`), a **binding** (`LOCAL`: visible only in the file; `GLOBAL`: visible to others; `WEAK`: global, but may be overridden or absent), a **visibility** (`DEFAULT`, `HIDDEN`, ...), and the index of the section it lives in (`UND` means "undefined here, find it elsewhere": that is an import; `ABS` an absolute value). The variables and functions of `elfdemo`:

<!-- run: readelf -sW out/elfdemo_nopie | grep -E ' (table|motd|scratch|tp|cube|main)$' -->
```console
$ readelf -sW out/elfdemo_nopie | grep -E ' (table|motd|scratch|tp|cube|main)$'
    24: 0000000000402058     9 OBJECT  GLOBAL DEFAULT   15 motd
    25: 0000000000404020    16 OBJECT  GLOBAL DEFAULT   25 table
    35: 0000000000401163   139 FUNC    GLOBAL DEFAULT   13 main
    37: 0000000000404060   256 OBJECT  GLOBAL DEFAULT   26 scratch
    38: 0000000000404030     8 OBJECT  GLOBAL DEFAULT   25 tp
    40: 0000000000401156    13 FUNC    GLOBAL DEFAULT   13 cube
```

Match them to the source: `table` (16 bytes, four ints) and `tp` (8 bytes, a pointer) are in `.data` (the number in the `Ndx` column is a section index), `scratch` is 256 bytes of `.bss`, `motd` is `.rodata`, `main` and `cube` are `FUNC` in `.text`. `greet` is not in this list because it is **undefined** here (`UND`): it is an import, a name the loader will look up in `libgreet.so`. `square` is missing: it is a `static` function that the compiler inlined into `cube`, so there is nothing to name:

<!-- run: nm out/elfdemo_nopie | grep -c square -->
```console
$ nm out/elfdemo_nopie | grep -c square
0
```

What does stripping remove, and what survives?

<!-- run: nm out/elfdemo_nopie | wc -l -->
```console
$ nm out/elfdemo_nopie | wc -l
36
```
<!-- run: nm -D out/elfdemo_nopie | wc -l -->
```console
$ nm -D out/elfdemo_nopie | wc -l
6
```
<!-- run: nm out/elfdemo_stripped -->
```console
$ nm out/elfdemo_stripped
nm: out/elfdemo_stripped: no symbols
```
<!-- run: nm -D out/elfdemo_stripped | grep -E ' (U greet|U __printf_chk)$' -->
```console
$ nm -D out/elfdemo_stripped | grep -E ' (U greet|U __printf_chk)$'
                 U greet
```

The first count is the whole `.symtab`, the second the dynamic symbols (which are the file's *interface*: what it imports and what it exports). On the stripped file `nm` has nothing, but `nm -D` still shows `greet` and `__printf_chk`. This is the first thing to remember about stripped binaries: **they keep their interface.** The names of the functions it *exports to others* and *imports from others* are still there. That is what Chapter 8's import analysis relied on.

A detail worth seeing once: the linker rewrites visibility. In `libgreet.c` the function `helper` is declared `visibility("hidden")`; in the object file it is `GLOBAL HIDDEN`, but in the linked library the linker has made it `LOCAL`, because a hidden symbol can never be seen from outside the shared object:

<!-- run: readelf -sW out/libgreet.o | grep ' helper$' -->
```console
$ readelf -sW out/libgreet.o | grep ' helper$'
     8: 0000000000000000     9 FUNC    GLOBAL HIDDEN     1 helper
```
<!-- run: readelf -sW out/libgreet.so | grep ' helper$' -->
```console
$ readelf -sW out/libgreet.so | grep ' helper$'
    21: 0000000000001119     9 FUNC    LOCAL  DEFAULT   13 helper
```
<!-- run: readelf --dyn-syms -W out/libgreet.so | grep -c helper -->
```console
$ readelf --dyn-syms -W out/libgreet.so | grep -c helper
0
```

The last line says that `helper` is not in the dynamic table. To anyone who only has the stripped library, `helper` does not exist as a name.

## 15.6 Relocations: addresses that cannot be known until load time

A PIE or a shared object can be loaded at any address, so wherever its own data contains an address (a pointer to a table, a function pointer, the address of an imported function), that address has to be **fixed at load time**. A **relocation** is a record that says "at this offset, write this address". On x86-64 each record (`Elf64_Rela`) is 24 bytes: an offset, an info word (a symbol and a type) and an **addend**. The types you will meet constantly:

| Type | Meaning | Where it appears |
|---|---|---|
| `R_X86_64_RELATIVE` | write *load base* + addend. No symbol needed | pointers to the file's own data and code: `tp`, `.init_array` entries |
| `R_X86_64_GLOB_DAT` | write the *address of a symbol* into a GOT slot | the GOT: where code finds an imported function or variable (`__libc_start_main`) |
| `R_X86_64_JUMP_SLOT` | the same, for a function called through the PLT | `greet`, `__printf_chk` |
| `R_X86_64_64` | write symbol + addend (a data pointer to an import) | tables of function pointers to imports |
| `R_X86_64_COPY` | copy the symbol's initial value into this file's own `.bss` | an executable that reads a **variable** of a shared library |

[`elfparse.py relocs`](elfparse.py) lists the records of `elfdemo` from the dynamic section: the program header gives the address and size of the two tables (`.rela.dyn` and `.rela.plt`), and each record is 24 bytes.

<!-- run: python3 elfparse.py out/elfdemo relocs -->
```console
$ python3 elfparse.py out/elfdemo relocs
0x03d90  R_X86_64_RELATIVE                                 +0x1160
0x03d98  R_X86_64_RELATIVE                                 +0x1120
0x04008  R_X86_64_RELATIVE                                 +0x4008
0x04020  R_X86_64_RELATIVE                                 +0x4018
0x03fd8  R_X86_64_GLOB_DAT    __libc_start_main            +0x0
0x03fe0  R_X86_64_GLOB_DAT    _ITM_deregisterTMCloneTable  +0x0
0x03fe8  R_X86_64_GLOB_DAT    __gmon_start__               +0x0
0x03ff0  R_X86_64_GLOB_DAT    _ITM_registerTMCloneTable    +0x0
0x03ff8  R_X86_64_GLOB_DAT    __cxa_finalize               +0x0
0x04040  R_X86_64_COPY        greet_count                  +0x0
0x04048  R_X86_64_COPY        greet_banner                 +0x0
0x03fc8  R_X86_64_JUMP_SLOT   greet                        +0x0
0x03fd0  R_X86_64_JUMP_SLOT   __printf_chk                 +0x0
```

Four things to read in that list:

1. The first four `RELATIVE` records are the program's own pointers. `0x3d90` and `0x3d98` are `.init_array` and `.fini_array`, the start-up and shutdown code lists (Chapter 17). `0x4008` is a pointer in `.data` to itself (`__dso_handle`); and `0x4020` with the addend `0x4018` is **`tp`**. Look at the symbols:

<!-- run: readelf -sW out/elfdemo | grep -E ' (table|tp)$' -->
```console
$ readelf -sW out/elfdemo | grep -E ' (table|tp)$'
    26: 0000000000004010    16 OBJECT  GLOBAL DEFAULT   25 table
    38: 0000000000004020     8 OBJECT  GLOBAL DEFAULT   25 tp
```

`table` is at `0x4010`, so `&table[2]` is `0x4010 + 8 = 0x4018`; `tp` is at `0x4020`. The record means "at `0x4020`, write *base* + `0x4018`". The file itself stores the addend in that slot as well, so a file that has not been relocated shows a plausible but wrong pointer:

<!-- run: readelf -x .data out/elfdemo | grep 0x00004020 -->
```console
$ readelf -x .data out/elfdemo | grep 0x00004020
  0x00004020 18400000 00000000                   .@......
```

 Under the debugger, with the base at the address `gdb` picks when it turns address randomization off, the slot holds the relocated value:

<!-- run: gdb -batch -ex 'break main' -ex run -ex 'x/gx (long)&tp' out/elfdemo 2>&1 | tail -1 -->
```console
$ gdb -batch -ex 'break main' -ex run -ex 'x/gx (long)&tp' out/elfdemo 2>&1 | tail -1
0x555555558020 <tp>:	0x0000555555558018
```

The base is `0x555555554000`, and `0x555555554000 + 0x4018 = 0x555555558018`. As a picture:

```text
   in the file (and in memory before relocation)      in memory after the loader has run
   ┌──────────────────────────────────────┐          ┌────────────────────────────────────────┐
   │ .data   0x4020:  18 40 00 00 ...     │          │ .data  base+0x4020:  base+0x4018       │
   │                  (the addend)        │   ───>   │        (a real pointer into table[2]) │
   └──────────────────────────────────────┘          └────────────────────────────────────────┘
   .rela.dyn: { offset 0x4020, R_X86_64_RELATIVE, addend 0x4018 }   means:  *(base+0x4020) = base + 0x4018
```

That is the whole mechanism of a PIE: a table of "add the base here" records, applied once at start-up (a program that has many pointers has many records: §15.10 has curl with 1,765).

2. The five `GLOB_DAT` records are the slots of the GOT for imported *data and functions that code refers to through a pointer*. `__libc_start_main` is the C start-up function; `_ITM_*` and `__gmon_start__` are weak references that are usually absent (they resolve to zero).

3. **The two `COPY` records.** `greet_count` and `greet_banner` are *variables* of `libgreet.so`. The compiler, building a PIE, did not know whether they would be inside the executable or in a library, so the linker gave the executable its **own copy** of each in its `.bss` (`0x4040` and `0x4048`), and the loader copies the library's initial value over and makes the *library's own references point to the copy*. You can watch the loader bind that name both ways:

<!-- run: LD_DEBUG=bindings ./out/elfdemo 2>&1 | grep -E 'binding.*(greet_count|greet_banner)' | sed -E 's/^ +[0-9]+:\s+//; s|\./out/||g; s|/[^ ]*/||g' -->
```console
$ LD_DEBUG=bindings ./out/elfdemo 2>&1 | grep -E 'binding.*(greet_count|greet_banner)' | sed -E 's/^ +[0-9]+:\s+//; s|\./out/||g; s|/[^ ]*/||g'
binding file libgreet.so [0] to elfdemo [0]: normal symbol `greet_count'
binding file elfdemo [0] to libgreet.so [0]: normal symbol `greet_count'
binding file elfdemo [0] to libgreet.so [0]: normal symbol `greet_banner'
```

The first line says that `libgreet.so`'s own references to `greet_count` bind to the executable's copy. The next two are the loader resolving the `COPY` records: it looks the names up, finds the definitions in `libgreet.so`, and copies their initial values to the executable's slots. The result is one variable with one address, which both files use. (The program output confirms: `greet_count` was set to 100 by the library's constructor, `greet` made it 101, and `main` printed 101.)

```text
   without a copy relocation                         with one (what the linker did here)

   elfdemo (.bss)           libgreet.so (.data)      elfdemo (.bss)             libgreet.so (.data)
                            ┌───────────────┐        ┌───────────────┐          ┌───────────────┐
   (nothing)                │ greet_count   │        │ greet_count   │  <─ copy │ greet_count   │
                            └───────────────┘        │ at 0x4040     │  at load │ (initial 0)   │
   code in elfdemo needs a                           └───────────────┘          └───────────────┘
   GOT load for every access                         both files now use the executable's copy
```

For a reverse engineer: **a variable that seems to be defined in the executable may belong to a library**. Ghidra shows it as ordinary data in `.bss`; the `COPY` record is what gives it away.

4. The two `JUMP_SLOT` records are the PLT's slots (Chapter 4 §4.9). With `BIND_NOW` (§15.7) they are filled **at start-up**, not on first call: there is no lazy binding in this build.

`GNU_RELRO` (§15.3) is the final step: after the loader has processed all of these, it asks the kernel to make that part of the writable segment **read-only** (`mprotect`). The GOT can then no longer be overwritten by an attacker (or by you in a debugger, without extra effort: a stopped process lets you write anywhere, but the *program* cannot).

## 15.7 The dynamic section: the loader's instructions

`.dynamic` (found through `PT_DYNAMIC`) is an array of 16-byte records: a **tag** and a value. It is the loader's to-do list:

<!-- run: python3 elfparse.py out/elfdemo dynamic | head -9 -->
```console
$ python3 elfparse.py out/elfdemo dynamic | head -9
NEEDED       libgreet.so
NEEDED       libc.so.6
RUNPATH      $ORIGIN
INIT         0x1000
FINI         0x1204
INIT_ARRAY   0x3d90
INIT_ARRAYSZ 0x8
FINI_ARRAY   0x3d98
FINI_ARRAYSZ 0x8
```

| Tag | What the loader does with it |
|---|---|
| `NEEDED` | load this shared library (the name is a string in `.dynstr`). One record per library, in the order of the link command: **the order matters for symbol lookup** |
| `SONAME` | (in a library) the name by which this library is known |
| `RPATH`, `RUNPATH` | extra directories to search for the `NEEDED` libraries (`$ORIGIN` means "the directory of this file"). A relative or writable one is a security finding |
| `INIT_ARRAY`, `INIT_ARRAYSZ` | the array of functions to call before `main`: `0x3d90` is the same address as the first `RELATIVE` record above |
| `STRTAB`, `SYMTAB`, `GNU_HASH` | where the dynamic symbols and their names, and the hash table that finds a name fast, are |
| `RELA`, `RELASZ`, `JMPREL`, `PLTRELSZ` | the two relocation tables |
| `FLAGS`, `FLAGS_1` | behaviours: `BIND_NOW` (resolve everything at start-up), `NOW`, and **`PIE`** (the file is an executable, not a library) |
| `VERNEED`, `VERSYM`, `VERDEF` | symbol **versioning**: which version of a symbol is meant |

<!-- run: readelf -dW out/elfdemo | grep -E 'NEEDED|RUNPATH|FLAGS' -->
```console
$ readelf -dW out/elfdemo | grep -E 'NEEDED|RUNPATH|FLAGS'
 0x0000000000000001 (NEEDED)             Shared library: [libgreet.so]
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
 0x000000000000001d (RUNPATH)            Library runpath: [$ORIGIN]
 0x000000000000001e (FLAGS)              BIND_NOW
 0x000000006ffffffb (FLAGS_1)            Flags: NOW PIE
```

The order of events, from `execve` to `main`, as far as this file tells it (Chapter 17 follows it with a debugger):

```text
   kernel (execve)                  dynamic loader (ld.so, named by INTERP)                 the program
   ───────────────                  ──────────────────────────────────────                  ───────────
   read ELF header, program         for each NEEDED: find the file (RUNPATH, system paths),
   headers; map the LOAD            map its LOAD segments                                    .
   segments of the program;         process all relocations (RELATIVE, GLOB_DAT, ...)        .
   map the loader named by          make GNU_RELRO read-only (BIND_NOW: all slots bound)     .
   INTERP; jump to the loader  ──>  run the INIT_ARRAY of each library, then the program's   .
                                    jump to e_entry  ───────────────────────────────────>   _start -> main
```

The program needs `libgreet.so` and `libc.so.6`, looks for them next to itself (`$ORIGIN`) and in the system paths, and resolves everything at start-up. You can ask the loader to narrate. `LD_DEBUG=libs` prints the search and the order in which initialisation functions are called (I removed the directory names and process numbers):

<!-- run: LD_DEBUG=libs ./out/elfdemo 2>&1 | grep -E 'find library|calling init' | sed -E 's/^ +[0-9]+:\s+//; s|/[^ ]*/||' -->
```console
$ LD_DEBUG=libs ./out/elfdemo 2>&1 | grep -E 'find library|calling init' | sed -E 's/^ +[0-9]+:\s+//; s|/[^ ]*/||'
find library=libgreet.so [0]; searching
find library=libc.so.6 [0]; searching
calling init: ld-linux-x86-64.so.2
calling init: libc.so.6
calling init: libgreet.so
```

The library's constructor (`libgreet_init`, the one that sets `greet_count` to 100) ran when `libgreet.so` was initialised, **before `main`**, and after the libraries it depends on. That is the reason `greet` returned 101 and not 1. Chapter 17 follows the whole sequence.

**Versions.** `readelf -V` shows the version needs: the program asks libc for `printf` at version `GLIBC_2.3.4` (`__printf_chk`), `__cxa_finalize` at `GLIBC_2.2.5` and `__libc_start_main` at `GLIBC_2.34`:

<!-- run: readelf -V out/elfdemo | sed -n '/Version needs/,$p' | tail -5 -->
```console
$ readelf -V out/elfdemo | sed -n '/Version needs/,$p' | tail -5
 Addr: 0x0000000000000598  Offset: 0x00000598  Link: 5 (.dynstr)
  000000: Version: 1  File: libc.so.6  Cnt: 3
  0x0010:   Name: GLIBC_2.2.5  Flags: none  Version: 4
  0x0020:   Name: GLIBC_2.3.4  Flags: none  Version: 3
  0x0030:   Name: GLIBC_2.34  Flags: none  Version: 2
```

A binary built on a recent system can therefore refuse to run on an older one, with an error that names the missing version: it is also a **date stamp** (`GLIBC_2.34` cannot have been built before 2021).

## 15.8 Executables, PIEs, shared objects, static programs

The ELF `e_type` is not enough to name the kind. Compare the headers (this is the `kind` command of `elfparse.py`):

<!-- run: python3 elfparse.py kind out/elfdemo out/elfdemo_nopie out/elfdemo_static out/elfdemo_staticpie out/libgreet.so out/libgreet.o -->
```console
$ python3 elfparse.py kind out/elfdemo out/elfdemo_nopie out/elfdemo_static out/elfdemo_staticpie out/libgreet.so out/libgreet.o
elfdemo            DYN  interp=yes dynamic=yes DF_1_PIE=yes
elfdemo_nopie      EXEC interp=yes dynamic=yes DF_1_PIE=no
elfdemo_static     EXEC interp=no  dynamic=no  DF_1_PIE=no
elfdemo_staticpie  DYN  interp=no  dynamic=yes DF_1_PIE=yes
libgreet.so        DYN  interp=no  dynamic=yes DF_1_PIE=no
libgreet.o         REL  interp=no  dynamic=no  DF_1_PIE=no
```

| File | `e_type` | `INTERP` | `.dynamic` | `DF_1_PIE` | What it is |
|---|---|---|---|---|---|
| `elfdemo` | DYN | yes | yes | yes | a position-independent executable |
| `elfdemo_nopie` | EXEC | yes | yes | no | an executable at fixed addresses, dynamically linked |
| `elfdemo_static` | EXEC | no | no | no | a static executable: everything in one file, **no loader involved** |
| `elfdemo_staticpie` | DYN | no | yes | yes | static and relocatable: it relocates **itself** at start-up |
| `libgreet.so` | DYN | no | yes | no | a shared object |
| `libgreet.o` | REL | no | no | no | an object file: not runnable, input to the linker |

```text
   e_type?
   ├── REL  ───────────────────────────────────────────────> object file (input to the linker)
   ├── EXEC ── INTERP? ── yes ─> dynamically linked executable, fixed addresses
   │                   └─ no ──> static executable
   └── DYN  ── INTERP? ── yes ─> position-independent executable (DF_1_PIE set)
                       └─ no ──> .dynamic with DF_1_PIE? ── yes ─> static PIE
                                                          └─ no ──> shared object (a library)
```

The first and the fifth are both `DYN` and have a dynamic section: what makes the first an executable is the `INTERP` header (and `DF_1_PIE`, which is what `file` and `readelf` use to say "pie executable" rather than "shared object"). The static executable is the odd one: **no `INTERP`, no `.dynamic`, no shared libraries**. Its code includes the C library, so it is large and it has no imports to read:

<!-- run: ls -l out/elfdemo_nopie out/elfdemo_static | awk '{print $5, $9}' -->
```console
$ ls -l out/elfdemo_nopie out/elfdemo_static | awk '{print $5, $9}'
16152 out/elfdemo_nopie
817232 out/elfdemo_static
```
<!-- run: nm out/elfdemo_static | wc -l -->
```console
$ nm out/elfdemo_static | wc -l
1935
```

(This one is not stripped, so its names are all there. A *stripped* static program has no imports to read and no library names, and its library code must be recognized by what it does: Chapter 11 returns to that problem.) `file` is a quick test: `statically linked`, `static-pie linked`, `dynamically linked`.

**What makes an executable position-independent?** Nothing in the file's *format*: it is the same ELF with `e_type = DYN`, code that uses `rip`-relative addressing everywhere, and a table of `RELATIVE` relocations for its data pointers. The loader chooses a random base (ASLR) every run. This is why addresses in a PIE's disassembly are small (`0x1176`): they are **offsets from the base**, and Ghidra, which cannot know the base, shows them with its own default (`0x100000`, which is why Chapter 8 subtracts `0x100000` for file addresses).

## 15.9 Examining ELF files with the Binutils: which command for which question

| Question | Command |
|---|---|
| What kind of file is this? | `file F`, `readelf -h F` |
| What will be mapped, with what permissions? | `readelf -lW F` |
| What does the file need and where does it look? | `readelf -d F`, `ldd F` (**runs the loader**: do not use `ldd` on a file you do not trust; use `readelf -d`) |
| What does it import and export? | `nm -D F`, `readelf --dyn-syms -W F` |
| Which sections, how large, which flags? | `readelf -SW F` |
| What gets patched at load time? | `readelf -rW F` |
| What is in a section, as bytes? | `readelf -x .data F`, `objdump -s -j .rodata F` |
| What are the strings in `.rodata`? | `strings -t x F` (with the file offsets), `readelf -p .rodata F` |
| The machine code? | `objdump -d -M intel F` (**needs sections**); `llvm-objdump` is similar |
| Notes (build id, ABI)? | `readelf -n F` |
| What would the loader say? | `LD_DEBUG=libs,bindings ./F` (**runs the program**) |

Two cautions. **`ldd` and `LD_DEBUG` execute the file** (`ldd` is a shell script that runs the loader with the program, and an unusual loader can run code): use them only in an environment you have prepared for it (the safe-analysis rules of Chapter 1). And `readelf` and `objdump` are **parsers**, written in C, which have had vulnerabilities: a good reason to keep a VM.

## 15.10 A real program: curl's file

Chapter 8 gave you the case study's stripped `curl` (the build of curl 8.23.0 described in [the case study](../../case-study/README.md)). Every question of this chapter can be asked of it, and the answers fit on one screen:

<!-- run: python3 elfparse.py out/curl header -->
```console
$ python3 elfparse.py out/curl header
type DYN  machine 0x3e  entry 0xdeb0
program headers: 14 at 64, 56 bytes each
section headers: 30 at 776520, 64 bytes each; names in section 29
```
<!-- run: readelf -dW out/curl | grep -E 'NEEDED|FLAGS|RUNPATH' -->
```console
$ readelf -dW out/curl | grep -E 'NEEDED|FLAGS|RUNPATH'
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
 0x000000000000001e (FLAGS)              BIND_NOW
 0x000000006ffffffb (FLAGS_1)            Flags: NOW PIE
```
<!-- run: python3 elfparse.py out/curl relocs | awk '{print $2}' | sort | uniq -c | sort -rn -->
```console
$ python3 elfparse.py out/curl relocs | awk '{print $2}' | sort | uniq -c | sort -rn
   1765 R_X86_64_RELATIVE
    101 R_X86_64_JUMP_SLOT
     15 R_X86_64_GLOB_DAT
      5 R_X86_64_64
      3 R_X86_64_COPY
```

curl depends on **only the C library** (all of its other code is linked in: this is the build of the case study, and a package from your distribution would list a dozen libraries), it is a PIE with `BIND_NOW`, and it has **1,765 `RELATIVE` relocations**: 1,765 places in its data where a pointer to code or data, a table of option names, a table of state handlers, a table of callbacks, has to be written at load time. That number is a measure of *how much pointer-rich data the program has*, and tables of the kind Chapter 13 studied (dispatch tables, state tables) are what accounts for it. The 101 `JUMP_SLOT` records are 101 of the library functions it calls through the PLT.

## 15.11 Guided exercises

Each exercise is an investigation; the answers are in [`book_002/exercises/solutions/ch15/`](../../exercises/solutions/ch15/).

1. **The map of the process.** For `out/elfdemo_nopie`, list the `LOAD` segments with their permissions and compute, from the program header table alone, the size in memory of the whole image and the number of zero-filled bytes the loader must add. Which sections account for the zero-filled bytes?
2. **What does the loader need?** Without running `ldd`, say which libraries `out/elfdemo` needs, where it will look for them first, and which symbols of it are undefined. Then **prove** it by moving `out/libgreet.so` to another directory and running the program (put it back afterwards): what error do you get, and where in the file is the information it prints?
3. **Read a relocation.** Take the `RELATIVE` record for `tp` (§15.6) and verify the addend against the symbol table. Then take the first `JUMP_SLOT` record of `out/elfdemo` and find the address of its GOT slot in the section table: which section is it in?
4. **A parser check.** Use `elfparse.py` to list the program headers of `out/curl` and `out/libgreet.so` and compare with `readelf -lW`. How many `LOAD` segments does each have, and are the permissions the same pattern (`R`, `RE`, `R`, `RW`)?
5. **Without sections.** On `out/elfdemo_nosections`, use only `elfparse.py` and `readelf` to find the program's `NEEDED` libraries, its `RUNPATH`, and the number of relocations, and show that they are the same as for `out/elfdemo_stripped`.
6. **A survey.** Write a script that takes a directory and prints, for every ELF file in it, the kind (§15.8), the `NEEDED` libraries, the `RUNPATH` or `RPATH` if any, and whether the stack is executable. Run it on `out/`.

## 15.12 Independent challenge

`out/plugin` is a stripped shared object. **Do not read `samples/plugin.c`** (it is the answer key, together with `out/plugin_key`, which keeps the symbols). From the file alone, work out and write down:

1. its **soname**, its **dependencies** and its **search path** for them;
2. the functions and variables it **exports**, and the **version** attached to each name (two versions are involved: say what that probably means about the library's history);
3. the **imports**: which libraries each comes from;
4. the number of **constructors and destructors** it registers (the `INIT_ARRAY` and `FINI_ARRAY` sizes), and which one of the constructors is the library's own;
5. whether a function called `apply` can be called from outside (§15.5: how do you know without the source?).

Then check yourself with `out/plugin_host ./out/plugin` (it loads the library and calls three of its functions) and with the symbols of `out/plugin_key`. Write the result as a short **interface report**: what a programmer who wanted to link against this library would need to know.

## 15.13 Documentation exercise

1. In `elf(5)` (or the specification), find the meaning of **`STV_HIDDEN`**, and then verify with `readelf` what happens to a hidden symbol between the object file and the linked library (§15.5), and why `nm -D` cannot show it.
2. Find in the specification the rule for the **number of entries of `.dynsym`**. (Hint: the dynamic section has no tag for it. `elfparse.py` takes it from the distance between two tables; what do real loaders use, and what does `DT_GNU_HASH` have to do with it?) Check your answer on `out/libgreet.so`.
3. Look up `DF_1_PIE` in `elf.h` (or `<elf.h>` as installed on your machine) and find the value used in §15.8.

## 15.14 Summary

- An ELF file has two views. The **loader** reads the ELF header, the **program headers** and the **dynamic section**; the **linker** and most tools read the **section headers**. A file can lose one view and still work: without sections it runs; without segments it cannot.
- `PT_LOAD` segments are what is mapped: their permissions (`R`, `RE`, `RW`) and the difference between `memsz` and `filesz` (`.bss`) are the picture of the process before it runs. `INTERP` is the dynamic loader; `GNU_STACK` the stack permission; `GNU_RELRO` the part made read-only after relocation.
- `.symtab` (the linker's, removable) and `.dynsym` (the loader's, essential): a **stripped file keeps its interface**.
- Relocations patch addresses at load time: `RELATIVE` for the file's own pointers (that is what makes a PIE), `GLOB_DAT` and `JUMP_SLOT` for imports, `COPY` for a library's variable in an executable.
- The dynamic section says what to load (`NEEDED`), where to look (`RUNPATH`), what to run first (`INIT_ARRAY`), and how to behave (`FLAGS`).
- The kind of a file is a combination: `e_type`, `INTERP`, `.dynamic`, `DF_1_PIE`.

## 15.15 What to carry forward

Chapter 16 does the same for Windows: the PE format has the same two-view idea (sections for the linker, a header that says how to map them) but different words, and imports are not resolved by names in a symbol table but by a dedicated **import directory**. Chapter 17 uses everything here to follow what happens *before `main`*: the kernel, the loader, `NEEDED` libraries, relocations and initialisers, in order. Your own parser is the tool you will reuse: a reverse engineer who can write 150 lines to read a format understands it; and Chapter 24 writes parsers for formats nobody documented.

*Checked:* the listings and every output here are pinned to the files in this directory by `make prose`, and `make test` compares `elfparse.py` with `readelf` on six files, checks the facts of §15.6 (the relocation list, the COPY records and the base address under `gdb`) and runs the solutions. The pinned output was produced with GCC 15.2.0, binutils 2.46, glibc 2.43 on Ubuntu 26.04 x86-64: other versions change addresses, section counts and symbol versions. **Not tested:** 32-bit ELF, big-endian ELF, other architectures (the structure is the same; the relocation types are not), `DT_RELR` compressed relocations, TLS relocations, and the lazy-binding resolver (this build binds everything at start-up).
