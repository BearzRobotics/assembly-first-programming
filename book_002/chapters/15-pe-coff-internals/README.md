# Chapter 15 — PE/COFF Internals

<!-- Generated: edit README.tmpl.md and run `python3 fill_blocks.py`. -->

**Prerequisites:** [Chapter 14](../14-elf-internals/README.md) (the ELF chapter: this one is its Windows counterpart, and keeps comparing), [Chapter 3](../03-identifying-an-executable/README.md) (identifying a file), [Chapter 4](../04-reading-disassembly/README.md) (calls through a table of pointers), [Chapter 6](../06-recognizing-compiler-output/README.md) (the Microsoft x64 calling convention). [Book 1, Chapter 25](../../../book_001/chapters/25-c-ffi/README.md) built a Windows DLL with `lld-link`; you do not need it here. You need `llvm-readobj`, `llvm-pdbutil`, a MinGW-w64 `objdump`, `xxd`, Python 3 and (for §15.13) Ghidra. [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md) lists the packages; the PE tools are all Linux programs.

> **What was run, and what was not.** The files in this chapter are genuine PE32+ images, built **on Linux** by **MinGW-w64** (GCC 13, `x86_64-w64-mingw32-gcc`) and by **Clang 21.1.8 with `lld`** (for CodeView debug information); every number in §15.1 to §15.13 is read from them by a parser and cross-checked against `llvm-readobj` and `objdump`, and `make test` needs no Windows. **§15.14 was run on a real Windows 11 machine** (a virtual machine, `10.0.22631`, reached over `ssh`): the programs, where the loader put the images, the import address table of a running process, `kernel32.dll` as a *Microsoft-built* file, the PDB checks of WinDbg's console debugger `cdb`, and a build by Clang for the `msvc` target. Those runs are stored as transcripts in `vm/` (the text says *run on Windows 11* for what they show); the Linux-side checks compare the transcripts with the files. I also ran the programs under **Wine 10.0**, a compatibility layer that is *not* Windows. What was **not** run, and stays marked *from the documentation, not run*: Microsoft's compiler and linker (`cl`, `link.exe`, `dumpbin`: no Visual Studio Build Tools on that machine), PE-bear, CFF Explorer, Process Monitor and the other Sysinternals tools, TLS callbacks, delay-load and bound imports, and the loader-lock rules of `DllMain`. The files of §15.1 to §15.13 are *not* built by Microsoft's linker, so details of its output will differ from what you meet in the field: §15.14 shows a real Microsoft-built file, and §15.13 lists what to check.

**By the end of this chapter you can:**
- Read the **DOS header, the PE signature, the COFF header, the optional header** and its **data directories**, and say what each one is for.
- Convert between a **file offset**, an **RVA** and a **virtual address** by hand, and explain why they differ.
- Read the **section table**, including the long names that live in the COFF string table.
- Walk the **import directory** (names, hints, the import address table) and the **export directory** (names, ordinals, forwarders) with nothing but a hex dump and a calculator.
- Explain **base relocations** and **resources**, and extract the version information and strings of a program.
- Say where **debug information** lives for two different toolchains (DWARF sections; CodeView and a PDB), and how a debugger finds the PDB.
- Write down the structure of an unknown DLL.

<!-- diagrams: 6 -->

## 15.1 PE and COFF: the same two ideas as ELF, with other words

The **Portable Executable** format is what Windows runs: `.exe`, `.dll`, `.sys` and others. It is built on **COFF**, the Common Object File Format, which is also what an *object file* (`.obj`) is on Windows: the PE header contains a COFF header, and the PE file keeps the COFF symbol table if the linker did not strip it. The authority is Microsoft's **PE Format** document (Microsoft Learn, "PE Format"): every field name below is the one in it (`IMAGE_FILE_HEADER`, `IMAGE_OPTIONAL_HEADER64`, `IMAGE_SECTION_HEADER`, and so on, from `winnt.h`). The ideas are the ones of Chapter 14:

| Idea | ELF | PE |
|---|---|---|
| a header that identifies the file | ELF header | DOS header (`MZ`), `PE\0\0` signature, COFF header, optional header |
| what the loader maps | program headers → segments | the **section table** (PE has no separate segment table: sections are what is mapped) |
| address of the entry point | `e_entry` | `AddressOfEntryPoint` (an **RVA**) |
| what a PIE or `.so` needs when moved | relocations (`RELATIVE`...) | the **base relocation table** (`.reloc`) |
| what the file imports | `.dynsym` + `NEEDED` + GOT/PLT relocations | the **import directory**: a table per DLL, and the **IAT** |
| what the file exports | `.dynsym` (defined symbols) | the **export directory** |
| names for tools | `.symtab`, DWARF | COFF symbols, DWARF **or** CodeView in a separate **PDB** |
| non-code data | `.rodata` etc. | `.rdata`, **resources** (`.rsrc`: a tree of icons, strings, version info) |

Two more differences matter for a reverse engineer. In ELF the loader resolves an import **by looking the name up in a symbol table**, and the call usually goes through the PLT. In PE the import directory says "from `KERNEL32.dll`, the functions called `Sleep`, `WriteFile`..." and the loader writes the **address of each function into a slot of the IAT**; the code calls **through the slot**, `call [rip+slot]`. And the ELF loader works with *virtual addresses* only; PE works with **RVAs**: addresses *relative to the image base*, and most pointers inside the file's own tables are RVAs.

The lab files (the Makefile builds all of them):

| File | What it is |
|---|---|
| [`samples/pedemo.c`](samples/pedemo.c) → `out/pedemo.exe` | a console program: calls `kernel32` and the C runtime (`msvcrt`), links to `widget.dll` by name, looks one function of it up **by ordinal** at run time, has resources. `gcc -O1 -g`, DWARF debug information |
| `out/pedemo_cv.exe` | the same source built by **Clang + lld** with CodeView debug information and `out/pedemo_cv.pdb` |
| [`samples/widget.c`](samples/widget.c) → `out/widget.dll` | a DLL: two functions exported by name, one **by ordinal only**, one **forwarder** to `KERNEL32.Sleep` ([`widget.def`](samples/widget.def)) |
| `out/mystery.dll` | the independent challenge (a stripped DLL; its source and `out/mystery_key.dll` are the answer key) |

The layout of a PE file, from the front (the sizes are those of `pedemo.exe`; the sections' file offsets are in §15.5):

```text
   file offset
   0x0000  ┌──────────────────────────────────────────┐
           │ IMAGE_DOS_HEADER  (64 bytes, "MZ")       │   e_lfanew at 0x3c  ──────────┐
   0x0040  │ DOS stub  (16-bit code and a message)    │                               │
   0x0080  ├──────────────────────────────────────────┤  <────────────────────────────┘
           │ "PE\0\0"                                 │
           │ IMAGE_FILE_HEADER  (20 bytes: COFF)      │   machine, number of sections, ...
           │ IMAGE_OPTIONAL_HEADER64  (240 bytes)     │   entry point, ImageBase, flags,
           │    ... 16 data directories (RVA, size)   │   and the table of where the tables are
           │ section table (40 bytes per section)     │
   0x0600  ├──────────────────────────────────────────┤   SizeOfHeaders: sections start here
           │ .text    .data   .rdata  .pdata  .xdata  │   each on a FileAlignment (0x200) boundary,
           │ .idata   .tls    .rsrc   .reloc          │   each at its own RVA in memory
           │ .debug_*  (DWARF, in this MinGW build)   │
   0x37800 ├──────────────────────────────────────────┤
           │ COFF symbol table + string table         │   (in this MinGW build; Microsoft's linker omits it)
           └──────────────────────────────────────────┘
```

The two sources are short; here is the one program:

<!-- listing: samples/pedemo.c:1-31 -->
```c
/* pedemo.exe: the program Chapter 15 takes apart. It calls kernel32 and the C runtime (msvcrt), links to widget.dll by name,
   and looks one function of widget.dll up by ordinal at run time. */
#include <stdio.h>
#include <windows.h>

__declspec(dllimport) int widget_add(int a, int b);
__declspec(dllimport) const char *widget_name(int i);

int table[4] = {10, 20, 30, 40};
const char banner[] = "pedemo 1.0";
char scratch[512];

int main(void) {
    HANDLE out = GetStdHandle(STD_OUTPUT_HANDLE);
    DWORD written = 0;
    WriteFile(out, banner, (DWORD)sizeof banner - 1, &written, NULL);
    WriteFile(out, "\r\n", 2, &written, NULL);
    printf("widget_add(2, 3) = %d, widget_name(1) = %s\n", widget_add(2, 3), widget_name(1));
    HMODULE h = GetModuleHandleA("widget.dll");
    int (*secret)(void) = (int (*)(void))GetProcAddress(h, MAKEINTRESOURCEA(7));
    printf("ordinal 7 = %d\n", secret());
    char title[64];
    LoadStringA(GetModuleHandleA(NULL), 1, title, sizeof title);
    printf("%s, table[2] = %d\n", title, table[2]);
    return 0;
}
```

Run under Wine (this is not pinned: it is Wine's output on one machine, and the test only runs it if Wine is installed):

```console
$ wine out/pedemo.exe
pedemo 1.0
widget_add(2, 3) = 5, widget_name(1) = bellows
ordinal 7 = 42
pedemo resource string one, table[2] = 30
```

The same program **run on Windows 11** (build 10.0.22631: the transcript is `vm/pedemo-windows.txt`, §15.14):

<!-- run: cat vm/pedemo-windows.txt -->
```console
$ cat vm/pedemo-windows.txt
pedemo 1.0
widget_add(2, 3) = 5, widget_name(1) = bellows
ordinal 7 = 42
pedemo resource string one, table[2] = 30
```

[`pedump.py`](pedump.py) is a PE32+ reader written with `struct` and nothing else (about 300 lines); it does what the Windows loader does with the file, and the chapter's test compares it with `llvm-readobj` and `objdump -p`.

## 15.2 The DOS header and the stub

Every PE file starts like a 1980s DOS program, so that if you run it under DOS you get a polite message instead of garbage:

<!-- run: xxd -l 128 out/pedemo.exe -->
```console
$ xxd -l 128 out/pedemo.exe
00000000: 4d5a 9000 0300 0000 0400 0000 ffff 0000  MZ..............
00000010: b800 0000 0000 0000 4000 0000 0000 0000  ........@.......
00000020: 0000 0000 0000 0000 0000 0000 0000 0000  ................
00000030: 0000 0000 0000 0000 0000 0000 8000 0000  ................
00000040: 0e1f ba0e 00b4 09cd 21b8 014c cd21 5468  ........!..L.!Th
00000050: 6973 2070 726f 6772 616d 2063 616e 6e6f  is program canno
00000060: 7420 6265 2072 756e 2069 6e20 444f 5320  t be run in DOS
00000070: 6d6f 6465 2e0d 0d0a 2400 0000 0000 0000  mode....$.......
```

The first two bytes are `4d 5a`, **`MZ`** (the initials of Mark Zbikowski, the designer of the DOS executable format). Most of the 64-byte `IMAGE_DOS_HEADER` is obsolete; **two fields still matter**. The first is `e_magic`, `MZ`. The second is **`e_lfanew`**, at offset `0x3c`: the file offset of the real header. Here it is `80 00 00 00` = `0x80`. Between the header and `0x80` is the **DOS stub**: 16-bit code that prints "This program cannot be run in DOS mode." You can read it in the dump: that sentence is the most common string in all Windows executables, and a file where it is *missing* or *changed* was built or edited by something unusual.

<!-- run: python3 pedump.py out/pedemo.exe dos -->
```console
$ python3 pedump.py out/pedemo.exe dos
e_magic MZ, e_lfanew 0x80
```

A Microsoft-built file often has a block of bytes between the stub and the PE header that starts with `Rich`: the "Rich header", which records which tool versions built the object files. It is **not documented by Microsoft** (it is known from reverse engineering), and it is a forensic gold mine; the files here come from MinGW and have none:

<!-- run: grep -c Rich out/pedemo.exe -->
```console
$ grep -c Rich out/pedemo.exe
0
```

*(The count is of matching lines; 0 means no `Rich`. Whether a Microsoft-built file has one is from the literature, not run.)*

## 15.3 The PE signature and the COFF file header

At `e_lfanew` come the four bytes `50 45 00 00` (`PE\0\0`) and then the 20-byte **COFF file header**:

<!-- run: xxd -s 0x80 -l 24 out/pedemo.exe -->
```console
$ xxd -s 0x80 -l 24 out/pedemo.exe
00000080: 5045 0000 6486 1300 0000 0000 0078 0300  PE..d........x..
00000090: 5708 0000 f000 2600                      W.....&.
```

```text
   offset  0x80       0x84       0x86       0x88         0x8c          0x90       0x94       0x96
          ┌──────────┬──────────┬──────────┬────────────┬─────────────┬──────────┬──────────┬──────────┐
          │ "PE\0\0" │ Machine  │ NumberOf │ TimeDate   │ PointerTo   │ NumberOf │ SizeOfOp │ Charac-  │
          │          │          │ Sections │ Stamp      │ SymbolTable │ Symbols  │ tHeader  │ teristics│
          │ 50450000 │ 6486     │ 1300     │ 00000000   │ 00780300    │ 57080000 │ f000     │ 2600     │
          └──────────┴──────────┴──────────┴────────────┴─────────────┴──────────┴──────────┴──────────┘
          signature   0x8664     0x13 = 19   0 (see text)  0x37800       0x857      0xf0 = 240  0x0026
                      AMD64      sections                  (file offset) = 2135    bytes
```

Read it next to the dump: `6486` is `0x8664`, **AMD64**; `1300` is 19 sections; the time stamp is zero; the symbol table is at file offset `0x37800` and has `0x857` = 2,135 entries (the COFF symbols that MinGW leaves in a PE file; an MSVC-built file normally has none); the optional header is `0xf0` = 240 bytes (the size of the 64-bit one); and the characteristics are `0x26`.

<!-- run: python3 pedump.py out/pedemo.exe headers | sed -n '1,2p' -->
```console
$ python3 pedump.py out/pedemo.exe headers | sed -n '1,2p'
Machine AMD64  sections 19  timestamp 0x0  optional header 240 bytes
Characteristics EXECUTABLE_IMAGE LINE_NUMS_STRIPPED LARGE_ADDRESS_AWARE
```
<!-- run: llvm-readobj --file-headers out/pedemo.exe | grep -E 'Machine:|SectionCount|TimeDateStamp|SymbolCount|OptionalHeaderSize' -->
```console
$ llvm-readobj --file-headers out/pedemo.exe | grep -E 'Machine:|SectionCount|TimeDateStamp|SymbolCount|OptionalHeaderSize'
  Machine: IMAGE_FILE_MACHINE_AMD64 (0x8664)
  SectionCount: 19
  TimeDateStamp: 1970-01-01 00:00:00 (0x0)
  SymbolCount: 2135
  OptionalHeaderSize: 240
```

- **`Machine`**: `0x8664` x86-64, `0x14c` x86 (32-bit), `0xaa64` ARM64. Check it first (Chapter 3).
- **`TimeDateStamp`**: seconds since 1970 *when the file was linked*, **if the linker put it there**. It is a classic forensic field (build date, malware family clustering) and a classic lie: many modern linkers write a **hash instead** (a "reproducible build"), and anyone can edit it. Here it is zero, because I asked for a reproducible build (`--no-insert-timestamp`); a build without that flag has the time of the build, and then no two builds are identical.
- **`Characteristics`**: flags. `EXECUTABLE_IMAGE` (0x0002): a valid image; `LARGE_ADDRESS_AWARE` (0x0020): may use addresses above 2 GB; **`DLL` (0x2000)** distinguishes a DLL from a program; `RELOCS_STRIPPED` (0x0001) would mean the file *cannot* be moved. The 0x26 here is `EXECUTABLE_IMAGE | LINE_NUMS_STRIPPED | LARGE_ADDRESS_AWARE`.

<!-- run: file out/pedemo.exe out/widget.dll -->
```console
$ file out/pedemo.exe out/widget.dll
out/pedemo.exe: PE32+ executable for MS Windows 5.02 (console), x86-64, 19 sections
out/widget.dll: PE32+ executable for MS Windows 5.02 (DLL), x86-64, 19 sections
```

`file` reads the same fields: "PE32+" is the 64-bit optional header (the magic `0x20b`), "console" is the subsystem. The version "5.02" is the minimum OS version in the optional header.

## 15.4 The optional header and the data directories

The "optional header" is not optional in an executable. (The name is a historical accident: object files do not have it.) For a 64-bit image it is the `IMAGE_OPTIONAL_HEADER64`:

<!-- run: python3 pedump.py out/pedemo.exe headers | sed -n '3,5p' -->
```console
$ python3 pedump.py out/pedemo.exe headers | sed -n '3,5p'
entry RVA 0x1420  ImageBase 0x140000000  SectionAlignment 0x1000  FileAlignment 0x200
SizeOfImage 0x44000  SizeOfHeaders 0x600  Subsystem WINDOWS_CUI
DllCharacteristics HIGH_ENTROPY_VA DYNAMIC_BASE NX_COMPAT
```

| Field | Meaning |
|---|---|
| `Magic` | `0x10b` PE32 (32-bit), **`0x20b` PE32+** (64-bit): decides how to read the rest |
| `AddressOfEntryPoint` | an **RVA**: where execution starts. Here `0x1420` is `mainCRTStartup` (the C start-up code), **not `main`** (the same lesson as ELF's `_start`) |
| `ImageBase` | the address at which the linker *assumed* the image would be loaded: `0x140000000`, the MinGW default for a 64-bit program (Microsoft's own files agree: on Windows 11, `cmd.exe` prefers `0x140000000` and `kernel32.dll` and `shell32.dll` prefer `0x180000000`, §15.14) |
| `SectionAlignment`, `FileAlignment` | sections start at multiples of `0x1000` in memory and of `0x200` in the file |
| `SizeOfImage`, `SizeOfHeaders` | the memory size of the whole image (`0x44000`), and of everything before the first section |
| `Subsystem` | `3` = console, `2` = GUI, `1` = native (drivers), `10` = EFI application |
| `DllCharacteristics` | **load-time security flags**, in spite of the name; they apply to executables too |

The `DllCharacteristics` flags are the ones to read first on any file you analyse: **`DYNAMIC_BASE`** (`0x40`: the image may be loaded at a random address: ASLR), **`HIGH_ENTROPY_VA`** (`0x20`: ASLR over the whole 64-bit space), **`NX_COMPAT`** (`0x100`: DEP, the stack and heap are not executable), `NO_SEH` (`0x400`), `FORCE_INTEGRITY`, `TERMINAL_SERVER_AWARE` (`0x8000`). A file that **lacks** them is either old or built by someone who turned them off.

At the end of the optional header are the **16 data directories**: pairs of (RVA, size) that tell the loader where the tables are. Index 0 is exports, 1 imports, 2 resources, 3 exceptions, 4 certificates (this one is a *file offset*, not an RVA), 5 base relocations, 6 debug, 9 TLS, 12 the IAT, 13 delay-load imports, 14 the CLR header (a .NET assembly: Chapter 17). The nonzero ones of `pedemo.exe`:

<!-- run: python3 pedump.py out/pedemo.exe dirs -->
```console
$ python3 pedump.py out/pedemo.exe dirs
IMPORT         rva 0x00e000  size 0x07f0
RESOURCE       rva 0x010000  size 0x0350
EXCEPTION      rva 0x00b000  size 0x0468
BASERELOC      rva 0x011000  size 0x0074
TLS            rva 0x00a0a0  size 0x0028
IAT            rva 0x00e228  size 0x01c0
```

(No export directory: an executable normally exports nothing. No debug directory: this build has DWARF, which does not use one, §15.11.)

## 15.5 Three kinds of address

A PE file has **three** coordinate systems, and confusing them is the most common beginner error:

```text
   file offset            RVA                          virtual address (VA)
   ───────────            ───                          ────────────────────
   a position in the      a position in the loaded     RVA + the address where
   file on disk           image, counted from the      the image was loaded
                          image base                   (ImageBase if not moved)

      0x9e50          ->  0xe250 (in .idata)      ->   0x14000e250
                          = file offset - section's        = ImageBase + RVA
                            PointerToRawData + section's
                            VirtualAddress
```

Sections are placed at different positions in the file and in memory: the file aligns sections to `0x200`, memory to `0x1000`. So within one section, **offset = RVA − `VirtualAddress` + `PointerToRawData`**. The section table of the DLL:

<!-- run: python3 pedump.py out/widget.dll sections | head -11 -->
```console
$ python3 pedump.py out/widget.dll sections | head -11
[ 0] .text      rva 0x001000  vsize 0x01430  raw 0x00600 +0x01600  CODE EXECUTE READ
[ 1] .data      rva 0x003000  vsize 0x00080  raw 0x01c00 +0x00200  INITIALIZED_DATA READ WRITE
[ 2] .rdata     rva 0x004000  vsize 0x005b8  raw 0x01e00 +0x00600  INITIALIZED_DATA READ
[ 3] .pdata     rva 0x005000  vsize 0x001c8  raw 0x02400 +0x00200  INITIALIZED_DATA READ
[ 4] .xdata     rva 0x006000  vsize 0x00164  raw 0x02600 +0x00200  INITIALIZED_DATA READ
[ 5] .bss       rva 0x007000  vsize 0x00110  raw 0x00000 +0x00000  UNINITIALIZED_DATA READ WRITE
[ 6] .edata     rva 0x008000  vsize 0x000a2  raw 0x02800 +0x00200  INITIALIZED_DATA READ
[ 7] .idata     rva 0x009000  vsize 0x00388  raw 0x02a00 +0x00400  INITIALIZED_DATA READ
[ 8] .tls       rva 0x00a000  vsize 0x00010  raw 0x02e00 +0x00200  INITIALIZED_DATA READ WRITE
[ 9] .reloc     rva 0x00b000  vsize 0x00050  raw 0x03000 +0x00200  INITIALIZED_DATA DISCARDABLE READ
[10] .debug_aranges rva 0x00c000  vsize 0x00280  raw 0x03200 +0x00400  INITIALIZED_DATA DISCARDABLE READ
```

(The first eleven of its 19 sections.)

Read one line: `.rdata` is at RVA `0x4000` with `vsize 0x5b8` bytes in memory, and in the file it starts at offset `0x1e00` with `0x600` bytes (the file rounds the size up to a multiple of `0x200`). So RVA `0x4020` is at file offset `0x4020 - 0x4000 + 0x1e00 = 0x1e20`: the tool does the same calculation.

<!-- run: python3 pedump.py out/widget.dll rva 0x4020 -->
```console
$ python3 pedump.py out/widget.dll rva 0x4020
RVA 0x4020: section .rdata, file offset 0x1e20
```

Two things to notice in the table. **`.bss`** has raw size 0 in the file but a virtual size (`0x110`): zero-filled memory, exactly as in ELF. And the **section flags** are the PE's permissions: `CODE EXECUTE READ` for `.text`, `READ WRITE` for `.data`, `READ` for `.rdata`: a section that is both `WRITE` and `EXECUTE` is a finding. The tail of the table is the first surprise in a MinGW file: the debug sections (`.debug_info`...) are **sections**, with names longer than the eight bytes a section header has room for. §15.11 explains the trick.

## 15.6 Imports: the import directory and the IAT

An executable does not know where `WriteFile` is: it is in `KERNEL32.dll`, which Windows loads at some address that changes from one boot to the next. The import directory tells the loader what to bring and where to put it. For each DLL there is an `IMAGE_IMPORT_DESCRIPTOR` (20 bytes) with two parallel arrays of 8-byte entries: the **import lookup table** (ILT, also called the "import name table") and the **import address table** (IAT). Each entry says "the function with this hint and name" (or, if the top bit is set, "the function with this **ordinal**"):

```text
   .idata (the import directory)                                       the loader at load time
   ┌─────────────────────────────┐
   │ IMAGE_IMPORT_DESCRIPTOR #1  │   OriginalFirstThunk ──> ILT (KERNEL32): [ RVA ─┐ ][ RVA ─┐ ]..[ 0 ]
   │  Name ──> "KERNEL32.dll"    │                                                 │          │
   │  FirstThunk ───────────┐    │                                    hint/name <──┘          │
   │ IMAGE_IMPORT_DESCRIPTOR #2  │                                    ┌─────────────────┐     │
   │  (msvcrt.dll) ...           │                                    │ 02 fd "GetStd.."│     │
   │ ... zero descriptor ends it │                                    │ (hint 768, name)│<────┘
   └─────────────────────────────┘                                    └─────────────────┘
                                  └─> IAT (KERNEL32): in the FILE a copy of the ILT: [ RVA ][ RVA ]..
                                                      in MEMORY (after loading): [ address of GetStdHandle ][ ...]
   code:   call QWORD PTR [rip + IAT slot]   ──  calls through the slot the loader has filled
```

The walk, by pedump (the list is long because **the C runtime's start-up code imports its own functions**: of the 17 `KERNEL32` imports only `GetModuleHandleA`, `GetProcAddress`, `GetStdHandle` and `WriteFile` are called by `pedemo.c`; the others belong to the MinGW start-up code, its `printf`, its locking and its exception handling):

<!-- run: python3 pedump.py out/pedemo.exe imports | grep -E '^[A-Za-z0-9_]+\.[dD][lL][lL]' -->
```console
$ python3 pedump.py out/pedemo.exe imports | grep -E '^[A-Za-z0-9_]+\.[dD][lL][lL]'
KERNEL32.dll   (ILT 0xe068, IAT 0xe228)
msvcrt.dll   (ILT 0xe0f8, IAT 0xe2b8)
USER32.dll   (ILT 0xe200, IAT 0xe3c0)
widget.dll   (ILT 0xe210, IAT 0xe3d0)
```

The DLLs: `KERNEL32.dll`, `msvcrt.dll` (the C runtime: the one that ships with Windows), `USER32.dll` (for `LoadStringA`) and `widget.dll`. Each DLL's functions:

<!-- run: python3 pedump.py out/pedemo.exe imports | grep -A3 -E '^(widget|USER32)' -->
```console
$ python3 pedump.py out/pedemo.exe imports | grep -A3 -E '^(widget|USER32)'
USER32.dll   (ILT 0xe200, IAT 0xe3c0)
    LoadStringA  (hint 600)
widget.dll   (ILT 0xe210, IAT 0xe3d0)
    widget_add  (hint 0)
    widget_name  (hint 1)
```

`hint` is an index into the DLL's export name table: a *guess* that lets the loader find the name fast (it checks the hint first, and searches if it is wrong). It is not part of the function's identity. Now the call. This is the `GetStdHandle` call at the start of `main` (`mov ecx, 0xfffffff5` is `STD_OUTPUT_HANDLE` = -11, the argument of the Microsoft x64 convention in `ecx`):

<!-- run: x86_64-w64-mingw32-objdump -d -M intel --disassemble=main out/pedemo.exe | sed -n '13,14p' | expand | cut -c1-120 -->
```console
$ x86_64-w64-mingw32-objdump -d -M intel --disassemble=main out/pedemo.exe | sed -n '13,14p' | expand | cut -c1-120
   14000148c:   b9 f5 ff ff ff          mov    ecx,0xfffffff5
   140001491:   ff 15 b9 cd 00 00       call   QWORD PTR [rip+0xcdb9]        # 14000e250 <__imp_GetStdHandle>
```

`call QWORD PTR [rip+0xcdb9]` is `call [0x14000e250]`: the target is the **8-byte value stored in the IAT slot at `0x14000e250`**. Convert it with §15.5:

<!-- run: python3 pedump.py out/pedemo.exe rva 0xe250 -->
```console
$ python3 pedump.py out/pedemo.exe rva 0xe250
RVA 0xe250: section .idata, file offset 0x9e50
```

and look at the slot **in the file**: it holds the RVA of the hint/name entry (`0xe44e`), the same value as the ILT slot, because the loader has not run yet:

<!-- run: xxd -s 0x9e50 -l 8 out/pedemo.exe -->
```console
$ xxd -s 0x9e50 -l 8 out/pedemo.exe
00009e50: 4ee4 0000 0000 0000                      N.......
```

<!-- run: python3 pedump.py out/pedemo.exe rva 0xe44e -->
```console
$ python3 pedump.py out/pedemo.exe rva 0xe44e
RVA 0xe44e: section .idata, file offset 0xa04e
```
<!-- run: xxd -s 0xa04e -l 16 out/pedemo.exe -->
```console
$ xxd -s 0xa04e -l 16 out/pedemo.exe
0000a04e: 0003 4765 7453 7464 4861 6e64 6c65 0000  ..GetStdHandle..
```

`0xe44e` is file offset `0xa04e`, where the hint/name entry is: the 16-bit hint `0x0300` = 768 (little endian, `00 03`) and then the string `GetStdHandle`. **At run time the loader replaces this value by the real address** of `GetStdHandle` in `kernel32.dll`. A debugger that stops after loading shows an address in the middle of `kernel32.dll`; a static tool shows an RVA of a name. **Both are right.** §15.14 shows the slot in a running process on Windows (the address of `GetStdHandle` inside `KERNEL32`). The IAT is the PE's GOT, with no lazy binding (the loader resolves everything first, unless the file uses a *delay-load* import directory: *from the documentation, not run*).

Why this matters: (1) the list of imports is the best summary of what a program can do (Chapter 7); (2) a *call through the IAT* is an easily recognised pattern (`__imp_` is what the linker calls the slot: `__imp_GetStdHandle`); (3) a program can also bypass the table: `GetProcAddress` with a name or an **ordinal**, as `pedemo.c` does for `widget_secret`, leaves no trace in the import directory. §15.7 shows the ordinal.

## 15.7 Exports: names, ordinals and forwarders

A DLL says what it offers in the **export directory** (`IMAGE_EXPORT_DIRECTORY`, in `.edata`). It has three arrays, and the way they work together is a classic exercise:

```text
   AddressOfNames        AddressOfNameOrdinals       AddressOfFunctions  (the "export address table")
   (sorted name RVAs)    (one 16-bit index each)     (one RVA per exported ORDINAL - OrdinalBase)
   ┌───────────────┐     ┌──────────────┐            ┌──────────────────────────┐
   │ "widget_add"  │ ──> │      0       │ ─────────> │ [0] 0x1310  widget_add   │  ordinal 1
   │ "widget_name" │ ──> │      1       │ ─────────> │ [1] 0x1314  widget_name  │  ordinal 2
   │ "widget_sleep"│ ──> │      2       │ ─────────> │ [2] "KERNEL32.Sleep" *   │  ordinal 3
   └───────────────┘     └──────────────┘            │ [3..5] 0 (unused)        │
                                                     │ [6] 0x133d  (no name)    │  ordinal 7
   find by name: search the names, take the                                      
   same position in the ordinal array, use it as                                 
   an index into the address table                   * a "forwarder": the entry's RVA points INSIDE the
   find by ordinal: index = ordinal - OrdinalBase      export directory, at a string "DLL.Function"
```

<!-- run: python3 pedump.py out/widget.dll exports -->
```console
$ python3 pedump.py out/widget.dll exports
widget.dll: ordinal base 1, 7 functions, 3 names
    ordinal  1  widget_add     rva 0x1310
    ordinal  2  widget_name    rva 0x1314
    ordinal  3  widget_sleep   forwarder -> KERNEL32.Sleep
    ordinal  7  (no name)      rva 0x133d
```

The four lines are the DLL's whole interface. `widget_secret` has **no name**: the `.def` file gave it `@7 NONAME`, so only ordinal 7 reaches it. The `pedemo.c` program calls `GetProcAddress(h, MAKEINTRESOURCE(7))` and gets 42. Anyone who only *lists* the exports by name will miss it: **an export table without a name is a finding** (it is a way to hide an entry point; *run on Windows 11*: `shell32.dll` exports 2,001 functions and only 478 names, so most of its interface is reachable by ordinal alone, §15.14). `widget_sleep` is a **forwarder**: its table entry points inside the export directory to the string `KERNEL32.Sleep`, and a caller who asks `widget.dll` for `widget_sleep` is silently handed `KERNEL32.dll`'s `Sleep`. (*Run on Windows 11*: `kernel32.dll` forwards 206 of its 1,671 exports, 50 to `KERNELBASE`, 76 to `NTDLL` and 80 to "API sets" named `api-ms-win-*`; on Windows 11, `GetProcAddress(widget.dll, "widget_sleep")` returned the very address of `kernel32!Sleep`, §15.14.) The file's own check of the table, from the GNU tools:

<!-- run: x86_64-w64-mingw32-objdump -p out/widget.dll | sed -n '/^Export Address Table --/,/^$/p' -->
```console
$ x86_64-w64-mingw32-objdump -p out/widget.dll | sed -n '/^Export Address Table --/,/^$/p'
Export Address Table -- Ordinal Base 1
	          Ordinal  Address  Type
	[   0] +base[   1] 00001310 Export RVA
	[   1] +base[   2] 00001314 Export RVA
	[   2] +base[   3] 00008078 Forwarder RVA -- KERNEL32.Sleep
	[   6] +base[   7] 0000133d Export RVA
```

## 15.8 Base relocations

If the loader cannot place the image at `ImageBase` (the address is taken, or ASLR chose another), every **absolute** address inside the image must be corrected by the difference (the delta). The **base relocation table** (`.reloc`, data directory 5) lists the places. It is organised in **blocks, one per 4 KB page**: a block has the page's RVA, the block's size, and an array of 16-bit entries; the top 4 bits of an entry are the **type** and the low 12 bits the offset within the page:

```text
   .reloc:  ┌────────────────┬──────────────┬─────────┬─────────┬─────────┬──────────┐
            │ Page RVA 0x4000│ BlockSize 20 │ 0xA020  │ 0xA028  │ 0xA030  │ 0x0000   │ ...next block
            └────────────────┴──────────────┴─────────┴─────────┴─────────┴──────────┘
                                              │type 10  │         │         └ type 0: padding (ABSOLUTE)
                                              │off 0x020│  = RVA 0x4020 ...
   at load, for every DIR64 entry:   *(uint64 *)(base + RVA) += (actual base - ImageBase)
```

Type **10** is `IMAGE_REL_BASED_DIR64`: "add the delta to the 64-bit value here". Type 0 (`ABSOLUTE`) does nothing and pads a block to a multiple of four bytes. On 64-bit Windows these are the only two you normally see (the 32-bit one is type 3, `HIGHLOW`). The relocations of `widget.dll`:

<!-- run: python3 pedump.py out/widget.dll relocs | sed -n '1p;8,10p;33p' -->
```console
$ python3 pedump.py out/widget.dll relocs | sed -n '1p;8,10p;33p'
32 base relocations
    0x004020  type 10
    0x004028  type 10
    0x004030  type 10
    0x004000  type 0
```
<!-- run: python3 pedump.py out/widget.dll relocs | grep -c 'type 10' -->
```console
$ python3 pedump.py out/widget.dll relocs | grep -c 'type 10'
31
```

Look at the three entries at `0x4020`, `0x4028`, `0x4030`: they are the array `names[3]` of `widget.c`, three pointers. In the file they hold **virtual addresses assuming the preferred base**:

<!-- run: xxd -s 0x1e20 -l 24 out/widget.dll -->
```console
$ xxd -s 0x1e20 -l 24 out/widget.dll
00001e20: 0040 0080 0100 0000 0640 0080 0100 0000  .@.......@......
00001e30: 0e40 0080 0100 0000                      .@......
```

`00 40 00 80 01 00 00 00` is `0x0000000180004000`: the preferred base `0x180000000` plus RVA `0x4000`, where the string `"anvil"` is (and `0x180004006` is `"bellows"`, the next string). If the DLL is loaded at `0x7ffa00000000`, the loader adds `0x7ffa00000000 - 0x180000000` to each of the 31 `DIR64` entries (the 32nd is the padding entry, type 0). Compare with Chapter 14: this is what `R_X86_64_RELATIVE` did for a PIE; here the *file* stores the **final address assuming the preferred base** and a list of places to adjust, where ELF stored the *addend*. Pointers, tables of function pointers, vtables, jump tables of absolute addresses, strings referred to by data: each costs one entry. **Code uses `rip`-relative addressing on x86-64 and needs no relocation**, which is why the entries are all in data.

Two practical things: a file whose data directory 5 is empty and whose characteristics include `RELOCS_STRIPPED` can only run at its preferred base, and an image **with** relocations but **without** `DYNAMIC_BASE` (the challenge DLL) *will* be relocated, but only if its preferred address is not free (*run on Windows 11*: `mystery.dll` got its preferred base, and `mystery_key.dll`, which asks for the same one, was moved, §15.14).

## 15.9 Resources

Windows programs keep icons, dialogs, menus, strings and **version information** in the **resource section** (`.rsrc`), which is a small file system: a three-level tree of directories (type, then name or ID, then language) whose leaves are the data:

```text
   .rsrc  ┌──────────────┐
          │ root         │──┬── type 6  (RT_STRING)  ──── id 1 ──── language 1033 ──> data (136 bytes)
          │ (directory)  │  ├── type 10 (RT_RCDATA)  ──── id 1 ──── language 1033 ──> data (23 bytes)
          └──────────────┘  └── type 16 (RT_VERSION) ──── id 1 ──── language 1033 ──> data (456 bytes)
   leaf = IMAGE_RESOURCE_DATA_ENTRY: { RVA of the data, size, code page }
```

The source of the resources is [`samples/pedemo.rc`](samples/pedemo.rc); the resource compiler (`windres`) turned it into an object file, and the linker put the tree in `.rsrc`.

<!-- run: python3 pedump.py out/pedemo.exe resources -->
```console
$ python3 pedump.py out/pedemo.exe resources
STRING/1/1033  rva 0x100e8  136 bytes
RCDATA/1/1033  rva 0x10170  23 bytes
VERSION/1/1033  rva 0x10188  456 bytes
```
<!-- run: python3 pedump.py out/pedemo.exe rstrings -->
```console
$ python3 pedump.py out/pedemo.exe rstrings
string 1: pedemo resource string one
string 2: pedemo resource string two
```
<!-- run: python3 pedump.py out/pedemo.exe version -->
```console
$ python3 pedump.py out/pedemo.exe version
CompanyName = Example Workshop
FileDescription = Chapter 15 demo
FileVersion = 1.2.3.4
ProductName = pedemo
```

Notes. Type numbers are in `winuser.h` (`RT_STRING` is 6, `RT_RCDATA` 10, `RT_VERSION` 16, `RT_ICON` 3, `RT_MANIFEST` 24). A *string table* resource holds 16 strings at once, so the block whose ID is *n* holds string numbers 16(*n*−1) to 16*n*−1; the strings are **UTF-16**, which is why plain `strings` does not find them (`strings -el` does). The language 1033 is `0x409`, US English. The **version information** (`VS_VERSIONINFO`) is a tree of its own: company, product, original file name, version. It is the first thing to read in an unknown file: *the original file name inside a renamed copy gives the file away*, and *a mismatch between the file name, the version resource and the export directory's DLL name* is a classic sign of tampering or reuse. Resources are also where malware hides payloads (a "binary" `RCDATA` that the program decrypts at run time) and where compiled scripts live. And a manifest (type 24, not in this file) selects Windows behaviours, such as asking for administrator rights.

## 15.10 TLS and the other directories

You saw in `dirs` that the files have a TLS directory (index 9) and an exception directory (index 3, the `.pdata` table of function start/end/unwind addresses). On x64 Windows, **every function that is not a leaf has an entry in `.pdata`** with its start, end and an RVA into `.xdata` for its unwinding information: this is how the exception machinery knows how to unwind, and for a reverse engineer it is a **list of function boundaries**, available even in a stripped file (the PE counterpart of ELF's `.eh_frame`, Chapter 12; that every non-leaf function has an entry is from the documentation, not run). The TLS directory can also list **callbacks**: functions the loader runs *before the entry point*, which is a place where programs hide start-up code: *the loader's behaviour here is from the documentation, not run*. These files have a TLS directory because MinGW's runtime uses thread-local storage; I did not look at its callbacks.

## 15.11 Debug information: two worlds

There are two common ways a Windows toolchain gives a debugger its names and line numbers:

**1. DWARF, inside the file.** MinGW's `gcc -g` writes **DWARF** (the format of Linux and of Chapter 11's `-g` builds) into sections of the PE file itself: `.debug_info`, `.debug_line`... Those names are longer than 8 bytes, which is all a section header has for a name. The convention (from the COFF specification): the name field holds a **slash and a decimal offset** into the COFF **string table**, which comes right after the COFF symbol table. Here is the raw name of `.debug_info`, as `llvm-readobj` prints it:

<!-- run: llvm-readobj --sections out/pedemo.exe | grep -A1 'Name: .debug_info' -->
```console
$ llvm-readobj --sections out/pedemo.exe | grep -A1 'Name: .debug_info'
    Name: .debug_info (2F 31 39 00 00 00 00 00)
    VirtualSize: 0x14A7B
```

`2F 31 39` is the ASCII text `/19`: "the name is in the string table at offset 19". `pedump.py` resolves it (that is why its listing shows real names). Because the information is inside the file, it can be **stripped** like ELF's (`strip`), and the file carries it to every machine: a binary with `-g` is a Chapter 11 gift and a privacy leak at once. This build has **no debug directory**:

<!-- run: echo "debug directory entries: $(python3 pedump.py out/pedemo.exe debug | wc -l)" -->
```console
$ echo "debug directory entries: $(python3 pedump.py out/pedemo.exe debug | wc -l)"
debug directory entries: 0
```

**2. CodeView and a PDB, outside the file.** Microsoft's toolchain (and Clang's `-gcodeview`, with `lld`) puts the debug information in a separate **PDB** (Program Database) file. The executable contains only a **debug directory** entry of type `CODEVIEW` (2) that holds a signature `RSDS`, a **GUID**, an **age** and the **path of the PDB file**:

<!-- run: python3 pedump.py out/pedemo_cv.exe debug | sed -E 's/ [0-9]+ bytes//; s|/[^ ]*/||' -->
```console
$ python3 pedump.py out/pedemo_cv.exe debug | sed -E 's/ [0-9]+ bytes//; s|/[^ ]*/||'
CODEVIEW   pedemo_cv.pdb
```

(I removed the size and the directory part: the path stored in the file is the *absolute path on the machine that built it*, which here is a directory of my build. That is a real habit of the format: a PDB path in a binary tells you the **builder's directory layout and often the user name**, a well-known source of leaks, and a field that analysts read early.) The debugger finds the PDB by that path or in a symbol server, and **checks that the GUID and the age match**: a PDB from another build is refused (*run on Windows 11 with `cdb`, §15.14*). You can see the match:

<!-- run: llvm-readobj --coff-debug-directory out/pedemo_cv.exe | grep -E 'PDBAge|Type: CodeView' -->
```console
$ llvm-readobj --coff-debug-directory out/pedemo_cv.exe | grep -E 'PDBAge|Type: CodeView'
    Type: CodeView (0x2)
      PDBAge: 1
```
<!-- run: test "$(llvm-readobj --coff-debug-directory out/pedemo_cv.exe | sed -n 's/.*PDBGUID: //p')" = "$(llvm-pdbutil dump -summary out/pedemo_cv.pdb | sed -n 's/^ *GUID: //p')" && echo "the GUID in the executable is the GUID of the PDB" -->
```console
$ test "$(llvm-readobj --coff-debug-directory out/pedemo_cv.exe | sed -n 's/.*PDBGUID: //p')" = "$(llvm-pdbutil dump -summary out/pedemo_cv.pdb | sed -n 's/^ *GUID: //p')" && echo "the GUID in the executable is the GUID of the PDB"
the GUID in the executable is the GUID of the PDB
```

(I do not print the GUID: it depends on the path and the build.) The PDB itself (a format Microsoft documents in part, and LLVM documents in full: "The PDB File Format" in the LLVM documentation) holds the public symbols, the types, the line numbers and per-function data:

<!-- run: llvm-pdbutil dump -publics out/pedemo_cv.pdb | grep -E '`(main|widget_add|mainCRTStartup)`' | sed -E 's/^ *[0-9]+ \| //' -->
```console
$ llvm-pdbutil dump -publics out/pedemo_cv.pdb | grep -E '`(main|widget_add|mainCRTStartup)`' | sed -E 's/^ *[0-9]+ \| //'
S_PUB32 [size = 20] `main`
S_PUB32 [size = 32] `mainCRTStartup`
S_PUB32 [size = 28] `widget_add`
```

This is why the first question about a Windows binary is "do I have its PDB?": Microsoft publishes PDBs for its own system DLLs on a **symbol server**, and a debugger or Ghidra that can load them names every function. (*Run on Windows 11*: `cdb` fetched the PDB of `kernel32.dll` from Microsoft's public symbol server, §15.14. `symchk` was not run.)

## 15.12 DLL structure and the entry point

A DLL is a PE file with the `DLL` characteristic, an export directory, usually a relocation table, and an **entry point that is not `main`**: it is `DllMain`'s wrapper, called by the loader with a **reason**:

| Reason | Value | When |
|---|---|---|
| `DLL_PROCESS_ATTACH` | 1 | the DLL has just been loaded into a process |
| `DLL_THREAD_ATTACH` | 2 | a new thread starts in a process that has the DLL |
| `DLL_THREAD_DETACH` | 3 | a thread exits |
| `DLL_PROCESS_DETACH` | 0 | the DLL is being unloaded or the process exits |

(From `winnt.h` and the documentation of `DllMain`, which also lists strong restrictions on what `DllMain` may do: it runs while the **loader lock** is held, so loading another DLL from it can deadlock. *This is from the documentation, not run.*) The entry point of `widget.dll` is MinGW's `DllMainCRTStartup`, which initialises the C runtime and calls `DllMain` from `widget.c`.

<!-- run: python3 pedump.py out/widget.dll headers -->
```console
$ python3 pedump.py out/widget.dll headers
Machine AMD64  sections 19  timestamp 0x0  optional header 240 bytes
Characteristics EXECUTABLE_IMAGE LINE_NUMS_STRIPPED LARGE_ADDRESS_AWARE DLL
entry RVA 0x1200  ImageBase 0x180000000  SectionAlignment 0x1000  FileAlignment 0x200
SizeOfImage 0x1f000  SizeOfHeaders 0x600  Subsystem WINDOWS_CUI
DllCharacteristics HIGH_ENTROPY_VA DYNAMIC_BASE NX_COMPAT
```

The same checks as for the executable: `DLL` in the characteristics, `DYNAMIC_BASE` and `HIGH_ENTROPY_VA` set, the entry at RVA `0x1200`, and the preferred base `0x180000000` that I set on the command line (without `--image-base` the MinGW linker picks a *random* one, which also makes every build different: another sign that a stored `ImageBase` is data, not a fact). What makes a file a DLL is one flag and how it is used, not a different format: an `.exe` can have an export directory too (and be loaded with `LoadLibrary`), and `rundll32.exe` will call one exported function of a DLL as if it were a program (*from the documentation, not run*).

## 15.13 Examining PE files: tools

From **Linux**, which is what this book can run: `objdump -p` (the MinGW or LLVM one) prints the headers, the import and the export tables; `llvm-readobj --file-headers --sections --coff-imports --coff-exports --coff-resources --coff-basereloc --coff-debug-directory`; `llvm-objdump -d` disassembles; `strings -el` finds UTF-16 strings; `file`; and **Ghidra**, which has a PE loader that does all of §15.2 to §15.9 for you:

<!-- run: ../../tools/ghidra.sh out/pedemo.exe functions | grep -E ' (main|mainCRTStartup)$' -->
```console
$ ../../tools/ghidra.sh out/pedemo.exe functions | grep -E ' (main|mainCRTStartup)$'
140001420    34 mainCRTStartup
140001480   269 main
```

Ghidra got `main` and `mainCRTStartup` from the COFF symbol table, which this unstripped file still has. (On a stripped PE I expect it to know the entry point but not call anything `main`; I did not test that.) It also knows the Windows API: in its pseudocode the calls through the IAT have their real names and their argument types, and the calls by name **to widget.dll** are resolved too:

<!-- run: ../../tools/ghidra.sh out/pedemo.exe decompile main | grep -E 'GetModuleHandleA|GetProcAddress|widget_|GetStdHandle' -->
```console
$ ../../tools/ghidra.sh out/pedemo.exe decompile main | grep -E 'GetModuleHandleA|GetProcAddress|widget_|GetStdHandle'
  hFile = GetStdHandle(0xfffffff5);
  param2 = (char *)widget_name(1);
  param1 = widget_add(2,3);
  __mingw_printf("widget_add(2, 3) = %d, widget_name(1) = %s\n",param1,param2);
  pHVar1 = GetModuleHandleA("widget.dll");
  pFVar2 = GetProcAddress(pHVar1,(LPCSTR)0x7);
  pHVar1 = GetModuleHandleA((LPCSTR)0x0);
```

(Ghidra's output depends on its version; I pinned only the lines that name API calls, and the whole decompilation is not pinned. Its `0xfffffff5` is the same `-11`, printed as an unsigned number.) Note what it does with the **ordinal import**: `GetProcAddress(pHVar1,(LPCSTR)0x7)`: the `7` is a "pointer" with a tiny value, which is how the Windows API says "by ordinal" (the high bits of the pointer are zero).

On **Windows**: **WinDbg** and its console version **`cdb`** were run (§15.14); `dumpbin /headers`, `/imports`, `/exports`, `/dependents` and `/disasm` (Visual Studio's command-line tools) give the same facts as the commands above; **PE-bear**, **CFF Explorer** and **Detect It Easy** show the structure graphically and flag odd values; **Dependencies** (the modern `depends.exe`) shows the tree of DLLs; **Process Monitor** and **Process Explorer** (Sysinternals) show what a *running* program loads and touches (Chapter 21); **WinDbg** and **x64dbg** are the debuggers (Chapter 19). Of this list only WinDbg was run for this chapter: `dumpbin`, PE-bear, CFF Explorer, Detect It Easy, Dependencies and the Sysinternals tools are *from the documentation, not run*.

A checklist for a file you have not seen. 1. `MZ`, `PE\0\0`, `Machine`. 2. Characteristics: EXE or DLL? 3. `DllCharacteristics`: ASLR/DEP flags. 4. Subsystem. 5. Entry point: in which section? (An entry point **outside `.text`** is suspicious.) 6. Section names, sizes (a virtual size far larger than the raw size, or a section both writable and executable) and entropy. 7. Imports, grouped by DLL: what can it do? 8. Exports. 9. Resources, version info. 10. Debug directory: a PDB path? 11. Timestamp and checksum. 12. Whether the file has a certificate (directory 4: Authenticode). *Run on Windows 11*: `kernel32.dll` has one (directory 4, `0x41a0` bytes) and PowerShell's `Get-AuthenticodeSignature` says `Valid`; what a signature does and does not prove is *from the documentation, not run*.

## 15.14 Run on a real Windows machine

Everything so far was read from files. This section runs them. The machine is a **Windows 11** virtual machine (build `10.0.22631`, started in `virt-manager`) with the OpenSSH server turned on and two things installed with `winget`: **LLVM 23.1.5** (`clang`, `lld-link`, `llvm-readobj`) and **WinDbg 1.2611**, whose console debugger is **`cdb`**. I copied the files of this chapter into one directory (`C:\book2\ch15`), ran the commands over `ssh`, and stored what they printed in `vm/`. `make test` does not need the machine: it checks the stored transcripts against the files and the parsers. `make vm` runs [`vm/collect.sh`](vm/collect.sh) and regenerates them if you have a Windows machine reachable the same way (the script says what it needs); [Chapter 18](../18-building-a-windows-analysis-environment/README.md) builds such an environment properly. This one was not prepared for malware: the samples are ours and harmless, and I never ran anything else on it.

<!-- run: cat vm/windows-version.txt -->
```console
$ cat vm/windows-version.txt
Microsoft Windows [Version 10.0.22631.6199]
```

### 15.14.1 The programs run, and where the loader put them

`pedemo.exe` printed the four lines shown in §15.1, the same as under Wine. To see what the *loader* did, I wrote [`samples/vm/probe.c`](samples/vm/probe.c): it loads `widget.dll`, `mystery.dll`, `mystery_key.dll` and `pedemo.exe` with `LoadLibrary`, reads each file's **preferred base from the file** (the loader overwrites `ImageBase` in the mapped headers once it has relocated an image, so the mapped copy would give the wrong answer), compares it with where the image went, and asks what `GetProcAddress` returns for the forwarder and for the ordinal:

<!-- run: cat vm/probe.txt -->
```console
$ cat vm/probe.txt
MOVED widget.dll dynamicbase=1 moved=yes
MOVED mystery.dll dynamicbase=0 moved=no
MOVED mystery_key.dll dynamicbase=0 moved=yes
MOVED pedemo.exe dynamicbase=1 moved=yes
FORWARD widget_sleep -> KERNEL32.DLL ; kernel32!Sleep -> KERNEL32.DLL ; same address: yes
ORDINAL 7 = 42 ; by name: not found
```

Read it against §15.8. `widget.dll` has `DYNAMIC_BASE` and **was moved**, although its preferred base `0x180000000` was free: with ASLR the preferred base is a hint the loader is free to ignore. `mystery.dll` has no `DYNAMIC_BASE` and **stayed at its preferred base** `0x10000000`; `mystery_key.dll` is the same file with the same preferred base, and now that address was taken, so it **was moved anyway**, which is possible only because the file carries relocations (§15.8). `pedemo.exe` is `HIGH_ENTROPY_VA` and moved too. The loaded addresses are not pinned (they depend on the machine and on the ASLR state: in my runs they stayed the same when I ran the same files again and changed when I copied a new copy of a file to the machine, and I did not find out why); the preferred ones are in the file:

<!-- run: sed -E 's/loaded=0x7ff[0-9a-f]+/loaded=0x7ff.../' vm/probe-bases.txt -->
```console
$ sed -E 's/loaded=0x7ff[0-9a-f]+/loaded=0x7ff.../' vm/probe-bases.txt
BASE widget.dll preferred=0x180000000 loaded=0x7ff...
BASE mystery.dll preferred=0x10000000 loaded=0x10000000
BASE mystery_key.dll preferred=0x10000000 loaded=0xe90000
BASE pedemo.exe preferred=0x140000000 loaded=0x7ff...
```

The last two lines of `probe.txt` confirm §15.7 on Windows: the forwarder `widget_sleep` hands back the address of `kernel32`'s `Sleep` (the owner of both addresses is `KERNEL32.DLL`), and `widget_secret` is not found by name, only by ordinal 7.

### 15.14.2 The IAT of a running process

`cdb` starts a program, stops it at the loader's first breakpoint (after every import has been resolved and before the entry point), and then runs the commands of [`samples/vm/cdb-iat.cmd`](samples/vm/cdb-iat.cmd). The slot of `GetStdHandle` was at RVA `0xe250` in §15.6; `dq` prints the 8 bytes there, `ln` names the address, and `!dh` prints the headers **as mapped**:

<!-- run: sed -E 's/[0-9a-f]{8}`[0-9a-f]{8}/<address>/g' vm/cdb-iat.txt | sed -n '1,8p' -->
```console
$ sed -E 's/[0-9a-f]{8}`[0-9a-f]{8}/<address>/g' vm/cdb-iat.txt | sed -n '1,8p'
0:000> .echo ---iat
---iat
0:000> dq pedemo+0xe250 L1
<address>  <address>
0:000> ln poi(pedemo+0xe250)
(<address>)   KERNEL32!GetStdHandle   |  (<address>)   KERNEL32!SetFileCompletionNotificationModes
Exact matches:
    KERNEL32!GetStdHandle (<no parameter info>)
```

The slot holds an address inside `KERNEL32`: the loader did what §15.6 said. The header the debugger shows is the *same* header with the loaded image base, which is why the first line below is an address the file never contained (the other lines are the file's values):

<!-- run: sed -E 's/^[0-9a-f]{16} image base/<address> image base/' vm/cdb-iat.txt | grep -E 'image base|address of entry point|DLL characteristics|number of sections' -->
```console
$ sed -E 's/^[0-9a-f]{16} image base/<address> image base/' vm/cdb-iat.txt | grep -E 'image base|address of entry point|DLL characteristics|number of sections'
      13 number of sections
    1420 address of entry point
<address> image base
     160  DLL characteristics
```

### 15.14.3 A file built by Microsoft

The files of this book were not made by Microsoft's linker, so I looked at one that was: `C:\Windows\System32\kernel32.dll`. Two tools read it: `llvm-readobj` and PowerShell on the machine, and `pedump.py` and `richhdr.py` here, on a copy of the file (the copy is not stored in the repository; the transcripts are):

<!-- run: grep -vE '^(HEADER|SIGNATURE|SHA256|FileVersion|Characteristics: 0x0$)' vm/kernel32-powershell.txt -->
```console
$ grep -vE '^(HEADER|SIGNATURE|SHA256|FileVersion|Characteristics: 0x0$)' vm/kernel32-powershell.txt
RICH kernel32.dll: PE header at 0xe8; 'Rich' marker at 0xd8
Machine: IMAGE_FILE_MACHINE_AMD64 (0x8664)
Characteristics [ (0x2022)
MajorOperatingSystemVersion: 10
MajorSubsystemVersion: 10
MinorSubsystemVersion: 0
Subsystem: IMAGE_SUBSYSTEM_WINDOWS_CUI (0x3)
Characteristics [ (0x4160)
IMAGE_DLL_CHARACTERISTICS_DYNAMIC_BASE (0x40)
IMAGE_DLL_CHARACTERISTICS_GUARD_CF (0x4000)
IMAGE_DLL_CHARACTERISTICS_HIGH_ENTROPY_VA (0x20)
IMAGE_DLL_CHARACTERISTICS_NX_COMPAT (0x100)
EXPORTS total: 1671
FORWARDERS: 206
ForwardedTo: NTDLL.RtlAcquireSRWLockExclusive
ForwardedTo: NTDLL.RtlAcquireSRWLockShared
ForwardedTo: api-ms-win-core-libraryloader-l1-1-0.AddDllDirectory
```

* **Flags.** `Characteristics 0x2022` is `EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE | DLL`. `DllCharacteristics 0x4160` adds `DYNAMIC_BASE`, `HIGH_ENTROPY_VA`, `NX_COMPAT` and **`GUARD_CF`**: Control Flow Guard, which the MinGW files do not have.
* **The Rich header.** The first line says a `Rich` marker sits at `0xd8`, between the DOS stub and the PE header at `0xe8`. It is data the *linker* writes: a list of (tool id, build number, count) pairs, XOR-masked. `richhdr.py` decodes it, and the same decoder finds none in our files:

<!-- run: cat vm/kernel32-rich.txt -->
```console
$ cat vm/kernel32-rich.txt
Rich header: 'Rich' marker at 0xd8, mask 0xe4c72908, 9 entries, 1774 object files counted
  product id 0x0101 build 30795 used 4 times
  product id 0x0093 build 30729 used 203 times
  product id 0x0001 build 0 used 1341 times
  product id 0x0104 build 30795 used 10 times
  product id 0x0100 build 30795 used 1 times
  product id 0x0103 build 30795 used 5 times
```
<!-- run: python3 richhdr.py out/pedemo.exe -->
```console
$ python3 richhdr.py out/pedemo.exe
no Rich header
```
<!-- run: python3 richhdr.py out/msvc/hello_msvc.exe -->
```console
$ python3 richhdr.py out/msvc/hello_msvc.exe
no Rich header
```

  `kernel32.dll` has nine entries (the first six are shown) and counts 1,774 object files; what each product id stands for is community knowledge, not documentation I ran, and I leave it out. The point for the reader is the habit: a Rich header says *which toolchain built this file*, and a file claiming to be Microsoft-built that has none, or one built by MinGW that has one, is worth a second look.
* **Linker and bases.** The linker version of all three Microsoft files below is 14.30; the bases are the ones §15.4 said:

<!-- run: grep '^HEADER' vm/kernel32-powershell.txt -->
```console
$ grep '^HEADER' vm/kernel32-powershell.txt
HEADER kernel32.dll: linker version (major minor) and preferred ImageBase = 14 30 0x180000000
HEADER cmd.exe: linker version (major minor) and preferred ImageBase = 14 30 0x140000000
HEADER shell32.dll: linker version (major minor) and preferred ImageBase = 14 30 0x180000000
```

* **Debug directory and other directories.** `kernel32.dll` has a CodeView record naming `kernel32.pdb` and a `REPRO` record (the linker's `/Brepro`: the time stamp is a hash, which `cdb` printed below as "not a timestamp"); it also has an exception directory (`.pdata`), a load configuration directory, a delay-load directory and a **security directory**, i.e. an Authenticode signature:

<!-- run: cat vm/kernel32-debug.txt vm/kernel32-dirs.txt -->
```console
$ cat vm/kernel32-debug.txt vm/kernel32-dirs.txt
CODEVIEW  37 bytes  kernel32.pdb
POGO  1532 bytes
REPRO  36 bytes
EX_DLLCHARACTERISTICS  4 bytes
EXCEPTION      rva 0x0bb000  size 0x54cc
SECURITY       rva 0x0c3000  size 0x41a0
DEBUG          rva 0x08ad24  size 0x0070
LOAD_CONFIG    rva 0x0824c0  size 0x0140
DELAY_IMPORT   rva 0x09e228  size 0x0080
```

  PowerShell's `Get-AuthenticodeSignature` reported `Valid` for it. (I did not test what happens to the signature if a byte is changed, and `SECURITY` is the one directory whose "RVA" is a **file offset**, §15.4.)
* **Exports.** `kernel32.dll` exports 1,671 functions, all with names; 206 of them are forwarders, to three kinds of target. `shell32.dll` shows what an ordinal-only interface looks like: the ordinal base is 2, there are 2,001 functions and only 478 names.

<!-- run: cat vm/kernel32-exports.txt vm/shell32-exports.txt -->
```console
$ cat vm/kernel32-exports.txt vm/shell32-exports.txt
KERNEL32.dll: ordinal base 1, 1671 functions, 1671 names
50 to KERNELBASE
76 to NTDLL
80 to API sets (api-ms-win-*)
206 forwarders
SHELL32.dll: ordinal base 2, 2001 functions, 478 names
```

One caveat I noticed and did not chase. The file on disk said `10.0.22621.5624`, but the `kernel32.dll` that `cdb` found loaded in the process said `10.0.22621.5415` (§15.14.4). My explanation is that Windows had installed an update and not restarted, so the already-loaded copy of the system DLLs predates the file. I did not verify that, and the copy I parsed is the one on disk.

### 15.14.4 PDBs, a match and a mismatch

§15.11 said a debugger checks the GUID and age of a PDB. I built `hello_msvc.c` twice (§15.14.5), kept the PDB of the build run on Windows, and ran `cdb` on its executable with the right PDB next to it, and then with the **other build's PDB** renamed to the name the executable expects (`vm` holds both transcripts; `.reload /f` forces the load, `!sym noisy` makes the debugger say what it tries):

<!-- run: grep -E 'private symbols|private pdb symbols|x hello_vm|mainCRTStartup' vm/pdb-match.txt | sed -E 's/[0-9a-f]{8}`[0-9a-f]{8}/<address>/g' -->
```console
$ grep -E 'private symbols|private pdb symbols|x hello_vm|mainCRTStartup' vm/pdb-match.txt | sed -E 's/[0-9a-f]{8}`[0-9a-f]{8}/<address>/g'
DBGHELP: hello_vm - private symbols & lines
<address> <address>   hello_vm C (private pdb symbols)  c:\book2\ch15\hello_vm.pdb
0:000> x hello_vm!mainCRTStartup
<address> hello_vm!mainCRTStartup (void)
```
<!-- run: grep -E 'mismatched|no symbols|Symbol Loading Error' vm/pdb-mismatch.txt | sed -E 's/[0-9a-f]{8}`[0-9a-f]{8}/<address>/g' -->
```console
$ grep -E 'mismatched|no symbols|Symbol Loading Error' vm/pdb-mismatch.txt | sed -E 's/[0-9a-f]{8}`[0-9a-f]{8}/<address>/g'
DBGHELP: c:\book2\ch15\hello_vm.pdb - mismatched pdb
DBGHELP: C:\book2\ch15\hello_vm.pdb - mismatched pdb
DBGHELP: Couldn't load mismatched pdb for C:\book2\ch15\hello_vm.exe
DBGHELP: hello_vm - no symbols loaded
************* Symbol Loading Error Summary **************
<address> <address>   hello_vm C (no symbols)
```

With the right PDB the module is `(private pdb symbols)` and `mainCRTStartup` resolves; with the wrong one the debugger says **`mismatched pdb`**, looks in two more directories (not found), and ends with `no symbols`. Same file name, different GUID: refused.

The **symbol server** is the other half. `cdb` was pointed at Microsoft's public server (`srv*C:\book2\ch15\sym*https://msdl.microsoft.com/download/symbols`) and told to reload `kernel32.dll`; it downloaded `kernel32.pdb` into a directory named after the GUID and age:

<!-- run: sed -E 's/[0-9a-f]{8}`[0-9a-f]{8}/<address>/g; s/pdb\\[0-9A-F]{33}\\/pdb\\<GUID+age>\\/' vm/cdb-symsrv.txt | grep -E 'pdb symbols|x kernel32|GetStdHandle' -->
```console
$ sed -E 's/[0-9a-f]{8}`[0-9a-f]{8}/<address>/g; s/pdb\\[0-9A-F]{33}\\/pdb\\<GUID+age>\\/' vm/cdb-symsrv.txt | grep -E 'pdb symbols|x kernel32|GetStdHandle'
<address> <address>   KERNEL32   (pdb symbols)          c:\book2\ch15\sym\kernel32.pdb\<GUID+age>\kernel32.pdb
0:000> x kernel32!GetStdHandle*
<address> KERNEL32!GetStdHandleStub (GetStdHandleStub)
```

With the public symbols, the function that the export table calls `GetStdHandle` is named **`GetStdHandleStub`**: a debugger can show a name that differs from the export name. (Earlier, with no PDB, `cdb` printed `KERNEL32!GetStdHandle` for the same address: §15.14.2.)

### 15.14.5 One program, built for the `msvc` target by Clang on Windows

There is no Visual Studio on the machine, so no `cl` and no `link.exe`; but the Clang I installed can target Windows the way Microsoft's tools do. [`samples/vm/hello_msvc.c`](samples/vm/hello_msvc.c) declares three `kernel32` functions by hand (no SDK, no C runtime); `llvm-dlltool` makes the import library from [`samples/vm/kernel32.def`](samples/vm/kernel32.def); `clang --target=x86_64-pc-windows-msvc ... -fuse-ld=lld` produces the executable and a PDB. I built the same source with the same flags **on Linux** (Clang 21.1.8, [`vm/build_msvc.sh`](vm/build_msvc.sh)) and **on Windows** (Clang 23.1.5) and ran the Windows build there:

<!-- run: tail -1 vm/hello-vm.txt -->
```console
$ tail -1 vm/hello-vm.txt
hello from clang, lld-link, msvc target
```
<!-- run: python3 richhdr.py out/msvc/hello_msvc.exe -->
```console
$ python3 richhdr.py out/msvc/hello_msvc.exe
no Rich header
```

`lld`, like MinGW, writes no Rich header (the second block above). I did not run the Linux-built executable; `make test` parses it. The two builds are not identical, and the differences are a lesson on their own: time stamps are hashes (`/brepro`) and differ even between two builds on one machine, so I left them out; the rest is what two versions of `lld` lay out differently:

<!-- run: tail -n +3 vm/hello-compare.txt | grep -v PDBFileName -->
```console
$ tail -n +3 vm/hello-compare.txt | grep -v PDBFileName
51c51
<     ImportTableRVA: 0x20E4
---
>     ImportTableRVA: 0x2098
73c73
<     IATRVA: 0x2130
---
>     IATRVA: 0x20E0
123c123
<     VirtualSize: 0x190
---
>     VirtualSize: 0x140
```

The import table moved by `0x4c` bytes, the IAT with it, and one section is smaller. The `PDBFileName` of each executable is the **builder's absolute path** (on Linux one under this repository's directory, on Windows `C:\book2\ch15\hello_vm.pdb`), as §15.11 said:

<!-- run: tail -2 vm/hello-compare.txt | sed -E 's|PDBFileName: /.*/out/msvc/|PDBFileName: <repository>/.../out/msvc/|' -->
```console
$ tail -2 vm/hello-compare.txt | sed -E 's|PDBFileName: /.*/out/msvc/|PDBFileName: <repository>/.../out/msvc/|'
      PDBFileName: <repository>/.../out/msvc/hello_msvc.pdb
      PDBFileName: C:\book2\ch15\hello_vm.pdb
```

What §15.14 did *not* test: anything built by `cl` or `link.exe`, `dumpbin`, TLS callbacks (a callback is run by the loader before the entry point: *from the documentation, not run*), delay-load and bound imports, `DllMain` and the loader lock, `rundll32`, and Sysinternals (`winget` refused its download: the hash of the zip did not match the manifest, and I did not override that).

## 15.15 Guided exercises

Each exercise is an investigation; the answers are in [`book_002/exercises/solutions/ch15/`](../../exercises/solutions/ch15/).

1. **From an RVA to the instruction.** `widget_add` is at RVA `0x1310` in `out/widget.dll`. Find its section and file offset with §15.5's formula (then check with `pedump.py rva`), dump its bytes with `xxd`, and disassemble the same bytes with `objdump -d`. What does the function do, and how many bytes long is it?
2. **Walk an import by hand.** In `out/pedemo.exe`, find the `WriteFile` import: its hint and name entry, the slot in the ILT, the slot in the IAT, and the `call` in `main` that uses it. Fill in the three addresses (RVA of the IAT slot, file offset of the IAT slot, VA the disassembly shows) and say what the 8 bytes in the IAT slot *are in the file* and *will be at run time*.
3. **Read the export table by hand.** In `out/widget.dll`, find the export directory with a hex dump and the three arrays; look `widget_name` up by name; look ordinal 7 up by ordinal; and find the forwarder string. Which ordinal does `widget_sleep` have, which entries of the address table are empty, and how many names does the directory have for how many functions?
4. **Check the relocations.** For every `DIR64` relocation of `out/widget.dll`, read the 8-byte value at that RVA and check that it lies within `[ImageBase, ImageBase + SizeOfImage)`. Then compute what the value of the first `names` entry would be if the DLL were loaded at `0x7ffa00000000`.
5. **Resources.** List the resources of `out/pedemo.exe`, and print string 2, the `RCDATA` contents (as text), and the file version. Then find the same version string with `strings -el` and say where it is in the file (offset and section).
6. **Two toolchains.** Compare `out/pedemo.exe` and `out/pedemo_cv.exe`: which has a debug directory, which has DWARF sections, how many sections each has, and what is in the section called `.buildid` of the second. Show that the GUID in the executable is the PDB's.

## 15.16 Independent challenge

`out/mystery.dll` is a stripped DLL. **Do not read `samples/mystery.c`** (it, `mystery.def`, `mystery.rc` and `out/mystery_key.dll` are the answer key). From the file alone, write the **structure report**:

1. the **preferred base**, whether it can be **relocated** (has a relocation table, and the flag `DYNAMIC_BASE`) and the load-time security flags;
2. the **exports**: names, ordinals, which are **forwarders** and to what, which have no name;
3. the **imports** by DLL; one function is imported that *no exported function seems to use*: which, and where could it be called from?
4. the **sections**: which is not a standard one, and what does it contain?
5. the **resources**: strings and version information (what is the file's original name?);
6. the **entry point**: in which section, and the RVA.

Check against the key, then write one paragraph: what is this DLL, and what would you look at next?

## 15.17 Documentation exercise

1. In Microsoft's **PE Format** document find the rule that converts an RVA into a file offset; apply it to five RVAs of your choice in `out/pedemo.exe` and check each against `objdump -s --start-address`.
2. Find the table of **base relocation types**. Which types occur in `out/widget.dll` and `out/mystery.dll`? What is type 0 for, and why does a block end with one?
3. Find the **DllCharacteristics** values. Which flags does `out/mystery.dll` lack compared with `out/widget.dll`? What does the PE Format document say about `HIGH_ENTROPY_VA`?

## 15.18 Summary

- A PE file is an MZ stub, a `PE\0\0` signature, a COFF header, an optional header (with `ImageBase`, the entry point RVA, alignments, subsystem, `DllCharacteristics` and 16 data directories) and a section table, followed by the sections.
- Three coordinate systems: **file offset**, **RVA** (relative to the image base), **VA** (RVA + base). Within a section, offset = RVA − `VirtualAddress` + `PointerToRawData`.
- **Imports**: an import descriptor per DLL; the **ILT** names the functions, the **IAT** receives their addresses at load time; code calls through the IAT (`call [rip+slot]`). A `GetProcAddress` call leaves no trace in the table.
- **Exports**: names, an ordinal array and an address array; an entry can have no name, or be a **forwarder**.
- **Base relocations** are 16-bit entries in per-page blocks (type 10 = `DIR64`); they exist because files store final addresses for a preferred base.
- **Resources** are a tree (type, id, language); **version information** and strings are read there. **Debug information** is either DWARF in sections (names through the COFF string table) or CodeView plus a **PDB** found by GUID and path.
- What is real in this chapter is the file. What the Windows loader did with it was **run on Windows 11** in §15.14 (bases, relocation of a colliding image, forwarders, the IAT of a running process, PDB matching, a Microsoft-built `kernel32.dll`); the rest of the loader's behaviour (TLS callbacks, delay-load, `DllMain`'s loader lock) is from documentation, and every passage says which.

## 15.19 What to carry forward

Chapter 16 follows both loaders, ELF's and Windows', through to the first instruction of `main`, using this chapter and the last. Chapters 18 to 22 are the Windows part of the book: they assume you can read these headers, and they say, passage by passage, whether it was run on Windows 11 (as in §15.14) or written from documentation. Keep `pedump.py`: it is the template for the parsers of Chapter 23.

*Checked:* every listing and output here is pinned by `make prose`; `make test` compares `pedump.py` with `llvm-readobj` and `objdump -p` on five files, checks the claims of §15.5 to §15.12, runs the programs under Wine if it is installed (headless), checks the stored Windows transcripts of §15.14 against the files (they are consistent with the PE files and with each other; they are not re-run), and runs the solutions. The pinned output was produced with x86_64-w64-mingw32-gcc 13 (win32 threads), LLVM 21.1.8 and Ghidra 12.2 on Ubuntu 26.04; the transcripts of §15.14 with LLVM 23.1.5 and WinDbg 1.2611 on Windows 11 `10.0.22631`. **Not tested:** any file built by `cl` or `link.exe`; 32-bit PE (`PE32`) and ARM64 images; .NET assemblies (Chapter 17); delay-load imports; bound imports; TLS callbacks; `DllMain` and the loader lock; `rundll32`; the Sysinternals tools; what the `/GS`, CFG and CET records in the load configuration directory *do* (§15.14 only shows that the directory and the `GUARD_CF` flag are there).
