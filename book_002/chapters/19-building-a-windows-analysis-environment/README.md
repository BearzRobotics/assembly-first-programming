# Chapter 19 — Building a Windows Analysis Environment

<!-- diagrams: 4 -->

**Prerequisites:** [Book 1, Chapter 2](../../../book_001/chapters/02-first-executable/README.md) (the toolchain), Book 2, [Chapter 2](../02-building-the-analysis-workbench/README.md) and [Chapter 3](../03-identifying-an-executable/README.md) (the workbench; identifying an executable), Chapter 7 (the Microsoft x64 section), and [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md) (Linux or WSL).

**By the end of this chapter you can:**
- Say which parts of a Windows analysis environment you can build and test on Linux, and which need a real Windows guest.
- Plan a Windows virtual machine for analysis: snapshots, an isolated network, no shared folders, a tool set, and a record of the versions.
- Read a PE file's headers, sections, imports and debug directory without a Windows machine, and explain every field you use.
- Explain what a PDB is, how a debugger finds the right one (GUID and age, then a symbol-server path), and what you lose without it.
- Tell a program built with debug information in a PDB from one built with DWARF inside the file, and from a stripped one.

## 19.1 What this chapter ran, and what it did not

Part IV is about Windows, and I have to be plain about the limit of this book's machine: **it has no Windows.** There is no Windows virtual machine on the computer that tested this book, and none can be assumed on yours. What *is* here, and what this chapter used:

- **Cross compilers.** clang 21.1.8 with `lld-link` builds real PE files for `x86_64-pc-windows-msvc` (with a PDB), and MinGW-w64 gcc 13 builds PE files with DWARF. They are the "Windows executables" of this chapter.
- **Static tools** that read PE files on Linux: `llvm-readobj`, `llvm-objdump`, `llvm-pdbutil`, `file`, Ghidra headless, `gdb` (which reads PE with DWARF), and `pe_info.py`, a small parser written for this book.
- **Wine** (`wine-10.0`), a *compatibility layer*: it runs Windows programs by reimplementing the Windows API on Linux. It is useful, and it is not Windows. Whatever Wine does, it did by its own code, so I label every Wine result "Wine".

- **A real Windows machine, late in the writing.** A Windows 11 guest (version 23H2, build 10.0.22631) became reachable over `ssh`. It has **WinDbg** installed (the Store package `Microsoft.WinDbg`, version 1.2611.4001.0) and LLVM. I ran the *same PE files* on it, natively, and I ran WinDbg's console engine `cdb.exe` on them. Everything marked **run on Windows 11 23H2 (10.0.22631)** was run there; its output is kept in [`transcripts/`](transcripts/) and pinned by the prose test (a Windows guest is only needed to *re-capture* it: `make windows`, section 19.13; the tests pass without one).

What I could **not** run: Process Explorer and the graphical tools of Sysinternals (the command-line and capture tools of the suite *were* run, see section 19.4), x64dbg, a kernel debugger, a virtual machine of my own (the guest was given to me; its hypervisor is not part of what I tested). Those parts of the chapter are written from the tools' documentation and marked **written from documentation, not run**. Where the text says what a Windows tool prints and the label is not "run on Windows", it is because I read it in the manual; I will not show you output of a tool I did not run.

<!-- expect: x86_64-w64-mingw32-gcc --version | head -1 => 13-win32 -->
<!-- expect: clang --version | head -1 => 21.1.8 -->
<!-- expect: lld-link --version => 21.1.8 -->
<!-- expect: ./winerun.sh --version => wine-10.0 -->

```text
 This book's machine                           A real Windows guest (not available here)
 ┌─────────────────────────────────────┐       ┌───────────────────────────────────────┐
 │ clang + lld-link  ─► symdemo.exe+pdb│       │ WinDbg      Process Monitor           │
 │ MinGW gcc         ─► hello_mingw.exe│       │ x64dbg      Process Explorer          │
 │ llvm-readobj, pe_info.py, Ghidra    │       │ Sysinternals (Sigcheck, Handle, ...)  │
 │ gdb (DWARF in the PE file)          │       │ the real KERNEL32 / NTDLL / USER32    │
 │ Wine 10.0  (compatibility layer)    │       │ symbol servers                        │
 └─────────────────────────────────────┘       └───────────────────────────────────────┘
        run and checked by `make test`            real Windows 11 guest: cdb and native runs
```

The point of Part IV is that the *method* is the same one you used on Linux: identify, read, form a hypothesis, test it. Chapter 19 builds the bench, Chapter 20 debugs, Chapter 21 follows the Windows API, and the later chapters of Part IV use what the bench can show.

## 19.2 The virtual machine (written from documentation; the guest itself was given)

The analysis target is a Windows **guest** in a virtual machine, never your own Windows installation. The reasons are the ones of Chapter 2: you want to be able to throw it away, to return to a known state, and to keep what you analyse away from what you care about.

Choose the hypervisor you know. On the Ubuntu or WSL host of this book the usual choices are **QEMU/KVM** (with `virt-manager` or a command line), **VirtualBox**, and, on a Windows host, **Hyper-V**. I will not tell you which Windows image to download or which licence applies: Microsoft's licence terms and offers change, and you must read the current ones yourself. What matters for analysis is the configuration:

1. **One clean base, then snapshots.** Install Windows, update it, install your tools, then take a snapshot called `base-clean`. Every investigation starts from a clone or a revert of that snapshot. A guest that "has been used" is a guest whose behaviour you cannot explain.
2. **A network you chose.** Start with **no network** or a **restricted** one. QEMU can give a guest no network device at all (`-nic none`), or an internal-only network (`-nic user,restrict=on`: QEMU's documentation says the guest is then isolated: it cannot contact the host, and no guest packets are routed to the outside, except through forwarding rules you add yourself). Both options are accepted by this machine's QEMU 10.2.1; I started QEMU paused with each and asked its monitor what network it had:

<!-- run: ./netcheck.sh restricted -->
```text
e1000e.0: index=0,type=nic,model=e1000e,macaddr=...
net: index=0,type=user,net=10.0.2.0,restrict=on
```

<!-- run: ./netcheck.sh none -->
```text
(no network devices listed above)
```

   That proves the option is accepted and what it creates; it does not boot Windows, and I did not boot one.
3. **No shared folders, no shared clipboard, no drag and drop** between guest and host while you analyse. Move a sample in by a read-only disk image or an ISO, and move your notes out the same way.
4. **Time and updates under your control.** Turn off automatic updates in the guest after the base is made, or a snapshot revert will bring back a different Windows than the one in your notes.
5. **Resources that make a debugger usable:** 4 GiB of memory or more, 2 or more CPUs, and a virtual disk that is not fixed to a size so small that symbol files fill it.

```text
   HOST (Linux, your files, your notes)
   ┌─────────────────────────────────────────────────────────────────┐
   │   samples/ (read-only ISO) ─────────────────┐                   │
   │                                             ▼                   │
   │   snapshot: base-clean ──► GUEST (Windows) ──► snapshot: after-run-1
   │                             │ WinDbg, Sysinternals, x64dbg      │
   │                             │ symbol cache C:\Symbols           │
   │   notes/ ◄── read-only ISO ─┘                                   │
   │                                                                 │
   │   guest network:  none   |   user,restrict=on   |   host-only   │
   │   NEVER:  bridged to your real network  (a sample could reach it)
   └─────────────────────────────────────────────────────────────────┘
```

## 19.3 Safe test environments

Everything in this book that you run is **written by us**: small, deterministic, harmless, with source in the repository. Real software is different, and the habits belong to the bench even when the samples are friendly:

- Know where a sample came from and write it down (name, size, SHA-256) *before* you run it.
- Analyse **statically first** (section 19.5): reading headers and imports costs nothing and runs nothing.
- Run only in a guest that is isolated, from a snapshot you will revert.
- Keep real credentials, browser profiles and your cloud accounts out of the guest.
- Write the **environment record** (section 19.8) so that someone else, or you in a year, can repeat the work.

This book does not teach you to build or to use malware, and it does not use any. If a file you meet in your own work is hostile, the discipline above is the minimum.

## 19.4 The tools of the guest (WinDbg and the Sysinternals command-line tools run on Windows; the rest written from documentation)

Install these in the base image, then snapshot. Names and install routes change, so treat this list as a map and use each tool's own current page.

| Need | Tool | What it is for |
|---|---|---|
| Debugger | **WinDbg** (Microsoft's debugger; the current version is installed from the Microsoft Store or `winget`, see the "Debugging Tools for Windows" documentation) | user-mode and kernel debugging, crash dumps, time-travel debugging, the symbol machinery of section 19.6. Chapter 20. |
| Debugger, alternative | **x64dbg** (open source, from x64dbg.com; it comes as x64dbg for 64-bit and x32dbg for 32-bit programs) | a graphical user-mode debugger many people find quicker for a first look; free |
| Observe | **Sysinternals** suite: Process Monitor, Process Explorer, Autoruns, Sigcheck, Handle, ListDLLs, Strings, TCPView | what a program does to files, the registry, processes, handles, DLLs and the network. Chapter 21. |
| Read | **PE tools:** `dumpbin` (comes with Visual Studio's build tools), PE-bear, CFF Explorer, Ghidra | headers, imports, resources, disassembly |
| Symbols | a local **symbol cache** (`C:\Symbols`) and Microsoft's public symbol server | names for Windows' own DLLs (section 19.6) |

**How the Sysinternals Suite got onto the guest (run on Windows 11 23H2, 10.0.22631).** I first tried the package manager, and `winget`'s download of the suite failed its hash check against the manifest; I did not override that. I downloaded the official `SysinternalsSuite.zip` directly from `download.sysinternals.com` instead, checked its Authenticode signatures (all `Valid`), and unpacked it into `C:\Tools\Sysinternals` (164 files). The zip's SHA-256 was `E7F49D1F4477E416B3051636DC44929B20AE025B46A1EE4CD8C1F1E869AF6AE6` when I took it on 2026-11-17; **Sysinternals updates its tools in place at the same address**, so a download on another day hashes differently, and a hash taken now is a record, not a promise. That is also why the record of section 19.8 has a "Sysinternals download date". Sigcheck, a tool of the suite, confirms the signature of five of the tools; and Autoruns' command-line version (`autorunsc64 -a * -c`) lists everything that starts at logon, boot, or by schedule as CSV. The guest's list is its own and is not kept; the transcript keeps only what does not depend on the machine: the columns, the categories, and that none of the book's own programs is in it:

<!-- run: cat transcripts/sysint-suite.txt -->
```text
# sigcheck64 Procmon64.exe handle64.exe autorunsc64.exe Listdlls64.exe strings64.exe   (Authenticode status of five of the tools)
verified: Signed Signed Signed Signed Signed
files in C:\Tools\Sysinternals: 164
# autorunsc64 -a * -c   (CSV: the columns, the categories present on this machine, and how many entries point into C:\book2)
columns: Time,Entry Location,Entry,Enabled,Category,Profile,Description,Company,Image Path,Version,Launch String
categories: Boot Execute Codecs Drivers Explorer Image Hijacks Internet Explorer Known DLLs LSA Providers Logon Network Providers Packaged Apps Print Monitors Scheduled Tasks Services Winlogon Winsock Providers
entries from C:\book2: 0
```

Chapter 21 uses Process Monitor and Handle on the chapter's own programs, and Chapter 22 uses Process Monitor, Strings and Sigcheck; Process Explorer is a graphical tool that I did not drive, and its description in these chapters is *written from documentation, not run*. [`vm_sysinternals.py`](../22-investigating-windows-applications/vm_sysinternals.py) records all of these transcripts.

On the Linux side of the bench, for the same questions, you already have the equivalents. This table is the one to keep, because it is what let this chapter test its reading of PE files without a guest:

| Question | On Windows | On this bench (run here) |
|---|---|---|
| Headers, sections | `dumpbin /headers` | `llvm-readobj --file-headers --sections`, `llvm-objdump -p`, `pe_info.py` |
| Imports | `dumpbin /imports` | `llvm-readobj --coff-imports`, `pe_info.py --imports` |
| Exports | `dumpbin /exports` | `llvm-readobj --coff-exports`, `pe_info.py --exports` |
| Disassembly | `dumpbin /disasm`, WinDbg `u` | `llvm-objdump -d --disassemble-symbols=...`, Ghidra |
| Debug information | WinDbg + PDB | `llvm-pdbutil`, Ghidra, `gdb` (DWARF) |

## 19.5 Examining Windows executables, without running them

Look at the first lab program. [`samples/symdemo.c`](samples/symdemo.c) is 45 lines: three functions of its own (`add`, `checksum`, a helper), three imports from `KERNEL32.dll`, and an entry point that writes one line and exits with status 3. It uses no C runtime and no Windows SDK header. `make` builds it by clang for the Windows target and links it by `lld-link`; the import library `kernel32.lib` comes from [`kernel32.def`](kernel32.def) by `llvm-dlltool`, because the real one is part of an SDK that is not here.

Start with the question every analysis starts with: *what is this file?*

<!-- run: file out/symdemo.exe out/hello_mingw.exe out/mystery18.exe -->
```text
out/symdemo.exe:     PE32+ executable for MS Windows 6.00 (console), x86-64, 3 sections
out/hello_mingw.exe: PE32+ executable for MS Windows 5.02 (console), x86-64, 18 sections
out/mystery18.exe:   PE32+ executable for MS Windows 6.00 (GUI), x86-64, 3 sections
```

`file` reads the PE headers: PE32+ (the 64-bit format; a 32-bit PE is "PE32"), the subsystem in brackets, the machine, the number of sections, and the minimum Windows version the linker wrote. For the details I wrote [`pe_info.py`](pe_info.py), about 250 lines that follow Microsoft's *PE Format* document. Writing a parser once is the best way to learn the format; I checked every field against `llvm-readobj` and `llvm-objdump -p` (the exercises do the same).

<!-- run: python3 -I pe_info.py --headers out/symdemo.exe -->
```text
format           PE32+
machine          x64 (AMD64)
subsystem        console
image kind       EXE
image base       0x140000000
entry point RVA  0x1080
file flags       EXECUTABLE_IMAGE LARGE_ADDRESS_AWARE
DllCharacteristics 0x8160  HIGH_ENTROPY_VA DYNAMIC_BASE NX_COMPAT TERMINAL_SERVER_AWARE
sections         3
```

Read it field by field.
- **machine** is the CPU: x64 here. The loader refuses an image for another CPU.
- **subsystem** tells Windows how to start the program: `console` attaches a console, `windows (GUI)` does not. It is a *flag in the file*, not a property of the code.
- **image base** is where the file asks to be loaded. 0x140000000 is the linker's default for 64-bit executables; the loader may place a position-independent image elsewhere, which leads to the next line.
- **DllCharacteristics 0x8160** is a bit set that says what the image supports: `DYNAMIC_BASE` (the loader may relocate it: ASLR), `HIGH_ENTROPY_VA` (the 64-bit ASLR may use the whole address space), `NX_COMPAT` (the data of the program is not executable), `TERMINAL_SERVER_AWARE`. These are the mitigation bits of the *file*. The name is old: executables have them too, not only DLLs.

```text
    PE FILE (what `file` and pe_info.py read)                 MEMORY, after the loader maps it
 offset 0   ┌──────────────────────┐                  base ┌──────────────────────┐
            │ MZ stub (DOS header) │                       │ headers              │
 e_lfanew ─►├──────────────────────┤                  +0x1000 ├────────────────────┤
            │ "PE\0\0"             │                       │ .text   (r-x)        │
            │ COFF header          │ machine, sections     ├──────────────────────┤
            │ optional header      │ entry, base, subsystem│ .rdata  (r--)        │
            │  data directories[16]│ imports, debug, ...   │  import table, IAT   │
            ├──────────────────────┤                       │  debug directory     │
            │ section table        │ name, rva, size, flags├──────────────────────┤
            ├──────────────────────┤  file alignment       │ .pdata  (r--)        │
            │ .text .rdata .pdata  │  ═══════════════►     └──────────────────────┘
            └──────────────────────┘  section alignment 0x1000 (a page)
```

The section table:

<!-- run: python3 -I pe_info.py --sections out/symdemo.exe -->
```text
name          vsize      rva  rawsize  flags
.text           226     1000      400  code execute read
.rdata          140     2000      200  initialized read
.pdata           30     3000      200  initialized read
```

Three sections, and every name means something. `.text` is the code (execute, read), `.rdata` is read-only data (including the import table and the debug directory), and `.pdata` holds the *unwind tables* that make Windows x64 exception handling and stack walking table-driven; Chapter 20 reads them. The sizes are in hexadecimal.

The imports are what the program asks Windows for. `pe_info.py` and `llvm-readobj` agree:

<!-- run: python3 -I pe_info.py --imports out/symdemo.exe -->
```text
kernel32.dll  ExitProcess
kernel32.dll  GetStdHandle
kernel32.dll  WriteFile
```

<!-- run: llvm-readobj --coff-imports out/symdemo.exe | grep -E 'Name:|Symbol:' -->
```text
  Name: KERNEL32.dll
  Symbol: ExitProcess (0)
  Symbol: GetStdHandle (0)
  Symbol: WriteFile (0)
```

Three functions of one DLL. That is the whole interface of this program with the system: `GetStdHandle` (which console?), `WriteFile` (write bytes), `ExitProcess` (stop with a status). Before you run anything you can already say *what this program can do to a machine*. Chapter 21 turns this reading into a method.

### The same program shape, built by MinGW

`hello_mingw.exe` does less (one `printf`) and carries far more, because MinGW links the C runtime.

<!-- run: python3 -I pe_info.py --headers out/hello_mingw.exe -->
```text
format           PE32+
machine          x64 (AMD64)
subsystem        console
image kind       EXE
image base       0x140000000
entry point RVA  0x1420
file flags       EXECUTABLE_IMAGE LINE_NUMS_STRIPPED LARGE_ADDRESS_AWARE
DllCharacteristics 0x0160  HIGH_ENTROPY_VA DYNAMIC_BASE NX_COMPAT
sections         18
```

<!-- run: python3 -I pe_info.py --imports out/hello_mingw.exe | awk '{print $1}' | sort | uniq -c -->
```text
     13 kernel32.dll
     32 msvcrt.dll
```

Two differences to notice. First, the MinGW build does not set the `TERMINAL_SERVER_AWARE` bit that the `lld-link` build sets by default: a linker's defaults are part of its fingerprint (Chapter 3's idea, now for PE). Second, it imports 32 functions from `msvcrt.dll`, the C runtime that every Windows has: `printf` is not in `KERNEL32`. The *sections* tell a third story:

<!-- run: python3 -I pe_info.py --sections out/hello_mingw.exe | awk 'NR>1{print $1}' | paste -sd' ' -->
```text
.text .data .rdata .pdata .xdata .bss .idata .tls .reloc .debug_aranges .debug_info .debug_abbrev .debug_line .debug_frame .debug_str .debug_line_str .debug_loclists .debug_rnglists
```

Eighteen sections, and half of them are named `.debug_...`. A COFF section name is only eight bytes, so a longer name is written into the file's string table and the section table keeps a reference (`/4`, `/19`...); `pe_info.py` follows it. Those sections are **DWARF**, the debug format of Linux, carried inside a Windows file. That is MinGW's choice, and it matters in section 19.6.

## 19.6 Symbols

A machine-code listing has addresses. People think in names. **Symbols** are the map between them, and on Windows the map is usually *not in the executable*. Microsoft's toolchain writes it to a separate **PDB** (program database) file: function names, types, source lines, locals. You ship the `.exe` and keep the `.pdb`. When you debug, the debugger must find the PDB that belongs to *exactly this build*, and it uses an identity check, not a file name.

### 19.6.1 The identity record

The linker puts into the executable's **debug directory** a **CodeView** record of type `RSDS`: a **GUID**, an **age** counter, and the PDB's file name *as it was when the program was linked*. (The GUID is a number the linker makes for each link; the age counts how many times the PDB was updated incrementally.)

<!-- run: python3 -I pe_info.py --debug out/symdemo.exe | sed -E 's/[0-9A-F]{32}/<GUID>/; /GUID  /d' -->
```text
debug entry      CodeView
  PDB name       symdemo.pdb
  age            1
debug entry      REPRO
symbol server    symdemo.pdb/<GUID>1/symdemo.pdb
```

I hid the GUID in that output on purpose: it depends on the compiler's exact build, and it is not what you should pin. What you should check is the *match*. The PDB has its own copy of the GUID and the age, and the debugger loads the PDB only if they are equal to the image's:

<!-- run: python3 -I guidmatch.py out/symdemo.exe out/symdemo.pdb -->
```text
match: out/symdemo.exe and out/symdemo.pdb agree on the GUID and on age 1
```

The other entry, `REPRO`, is there because I linked with `/brepro`: it asks `lld-link` to build the same file from the same input every time, so the "timestamp" of the file is a hash, not a date, and `llvm-objdump -p` prints a date in the year 2095 for it. A PE timestamp is only a time when the linker was asked for one. Remember it before you build a timeline from it.

### 19.6.2 Finding the PDB

The debugger looks for the PDB in the places that its symbol path names, and in the directory of the image. I will describe what I observed in a moment; first the names. The **symbol path** is a list of places. The symbol path is a list, in WinDbg set with `.sympath` or the environment variable `_NT_SYMBOL_PATH`, whose entries can be directories or **symbol servers**:

```text
   _NT_SYMBOL_PATH = srv*C:\Symbols*https://msdl.microsoft.com/download/symbols
                     └┬┘ └───┬────┘ └───────────────────┬─────────────────────┘
                   "symbol  local cache                  upstream: Microsoft's public symbol server
                    server"  (fills as you debug)
```

A server (or a cache) stores each file under a **key built from the identity record**: `NAME.pdb/<GUID without dashes><age in hex>/NAME.pdb`. Because the key contains the GUID and the age, a file cannot be mistaken for another build's file. `pe_info.py` computes the key:

<!-- run: python3 -I pe_info.py --debug out/symdemo.exe | sed -E 's/[0-9A-F]{32}/<GUID>/' | grep 'symbol server' -->
```text
symbol server    symdemo.pdb/<GUID>1/symdemo.pdb
```

```text
   debugger loads  symdemo.exe ──► RSDS: GUID + age + "symdemo.pdb"
        │
        ├─ 1. path inside the image, or beside the .exe ───► found? compare GUID and age ──► load / reject
        ├─ 2. each directory of the symbol path
        └─ 3. each server:  <server>/symdemo.pdb/<GUID><age>/symdemo.pdb
                              (a cache keeps a copy, so the next run is local)
        not found anywhere ──► "no symbols": addresses only, `module+0x1234`
```

For Windows' own DLLs the same mechanism gives you names like `KERNELBASE!CreateFileW` in WinDbg. **That is why a symbol path is the first thing you configure** (section 19.8). *Run on Windows 11 23H2 (10.0.22631), with `cdb`.* I copied `symdemo.exe` and `symdemo.pdb` to the guest and asked `cdb` for the symbols of the module. It found the PDB beside the program, **copied it into its symbol cache under the key above**, and listed the names:

<!-- listing: transcripts/windows-symbols.txt -->
```text
cdb -c 'x symdemo!*; lmvm symdemo; q'
<addr> symdemo!banner = char [30] "symdemo: checksum of "PE" is "
<addr> symdemo!add (int, int)
<addr> symdemo!checksum (unsigned char *, int)
<addr> symdemo!mainCRTStartup (void)
<addr> symdemo!to_decimal (unsigned int, char *)
<addr> symdemo!_imp_ExitProcess = <no type information>
<addr> symdemo!WriteFile (WriteFile)
<addr> symdemo!_imp_GetStdHandle = <no type information>
<addr> symdemo!ExitProcess (ExitProcess)
<addr> symdemo!GetStdHandle (GetStdHandle)
<addr> symdemo!_imp_WriteFile = <no type information>
start             end                 module name
<addr> <addr>   symdemo  C (private pdb symbols)  C:\ProgramData\dbg\sym\symdemo.pdb\<GUID+age>\symdemo.pdb
    Loaded symbol image file: C:\book2\ch18\symdemo.exe
    Image was built with /Brepro flag.
    Timestamp:        <hash> (This is a reproducible build file hash, not a timestamp)
```

The line `C (private pdb symbols)` is the state *loaded, with full symbols*; the path after it is the cache entry, and its two directory names are `symdemo.pdb` and the GUID plus the age: the key of this section. The seven names are Ghidra's seven names of section 19.6.3. I checked that the cache directory the debugger made is character for character the key that `pe_info.py` computes (the GUID itself is masked in the pinned text, because it depends on the compiler build):

<!-- listing: transcripts/windows-symkey.txt -->
```text
key computed by pe_info.py     symdemo.pdb/<GUID+age>/symdemo.pdb
key in cdb's symbol cache       symdemo.pdb/<GUID+age>/symdemo.pdb
the two keys are identical: yes
```

With the PDB *not* on the symbol path and not beside the image (a copy of the program in a directory of its own, the symbol path pointing at an empty directory), the same commands find nothing:

<!-- listing: transcripts/windows-nopdb.txt -->
```text
cdb -c 'x symdemo!*; lmvm symdemo; q'
start             end                 module name
<addr> <addr>   symdemo  C (no symbols)
    Loaded symbol image file: C:\book2\ch18\nopdb\symdemo.exe
```

`C (no symbols)`: the module is loaded and no name is available. And `!sym noisy` makes the debugger say where it looked. In this run the symbol path was the empty directory; the debugger tried it (and the `exe` and `symbols\exe` subdirectories of it, a convention of symbol directories), then found the PDB beside the image:

<!-- listing: transcripts/windows-noisy.txt -->
```text
cdb -c '!sym noisy; .reload /f symdemo.exe; q'
DBGHELP: <dir>\nopdb\symdemo.pdb - file not found
DBGHELP: <dir>\nopdb\exe\symdemo.pdb - file not found
DBGHELP: <dir>\nopdb\symbols\exe\symdemo.pdb - file not found
DBGHELP: symdemo - private symbols & lines
        <dir>\symdemo.pdb
```

Still *written from documentation, not run*: `.symfix C:\Symbols` sets the path to Microsoft's symbol server with a local cache, and `.reload` reloads modules. The guest can reach Microsoft's public symbol server (an HTTP request to it answered 200), but this chapter's programs are ours, so no Microsoft symbols were needed here; Chapter 21 uses them.


> **Look it up.** Microsoft's *PE Format* (learn.microsoft.com, "PE Format") for the debug directory and the CodeView record; the Debugging Tools for Windows documentation for "Symbol path", `.sympath`, `.symfix`, and the symbol-server key layout ("SymSrv"). I wrote the layout above from memory of those pages and verified the *computation* against a PDB built here; I did not fetch a file from a real symbol server.



### 19.6.3 What you see with the PDB, without it, and without debug information

Ghidra, run headless, applies the PDB that sits beside the executable. Here is the same program three ways: `out/symdemo.exe` (PDB beside it), `out/nopdb/symdemo.exe` (the same bytes, a directory with no PDB), and `out/symdemo-nodebug.exe` (built without `/debug`).

<!-- run: ../../tools/ghidra.sh out/symdemo.exe functions -->
```text
140001000    17 add
140001020    81 checksum
140001080   159 mainCRTStartup
140001130   196 to_decimal
140001200     6 ExitProcess
140001210     6 GetStdHandle
140001220     6 WriteFile
```

<!-- run: ../../tools/ghidra.sh out/nopdb/symdemo.exe functions -->
```text
140001000    17 FUN_140001000
140001020    81 FUN_140001020
140001080   159 entry
140001130   196 FUN_140001130
```

Same bytes, four functions where there were seven names. The `FUN_` names are Ghidra's, from addresses; `entry` is the entry point that the PE header names. The three tiny functions `ExitProcess`, `GetStdHandle` and `WriteFile` are import thunks (`jmp` through the import table) and the PDB names them; without it they do not even appear as functions in this analysis. `to_decimal`, a `static` function that the object file's symbol table does not export, is in the list with the PDB because the PDB has *module* symbols, the compiler's own view of every function. The build without `/debug` is the same as the missing-PDB case:

<!-- run: ../../tools/ghidra.sh out/symdemo-nodebug.exe functions -->
```text
140001000    17 FUN_140001000
140001020    81 FUN_140001020
140001080   159 entry
140001130   196 FUN_140001130
```

You can see a function's names in the PDB itself, without Ghidra. The *public* symbols of the PDB include the names the linker kept, with their section and offset:

<!-- run: llvm-pdbutil dump --publics out/symdemo.pdb | grep -o 'S_PUB32 .*' | grep -E '`(add|checksum|mainCRTStartup)`' | sort -->
```text
S_PUB32 [size = 20] `add`
S_PUB32 [size = 24] `checksum`
S_PUB32 [size = 32] `mainCRTStartup`
```

**With DWARF inside the file, you do not need the PDB.** The MinGW build carries its names in the executable, and `gdb` reads it:

<!-- run: gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'info line add' out/hello_mingw.exe -->
```text
Line 5 of "samples/hello_mingw.c" starts at address 0x140001480 <add> and ends at 0x14000148a <add+10>.
```

Strip it, and the names are gone, as on Linux in Chapter 3:

<!-- run: gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'info line add' out/hello_mingw-stripped.exe -->
```text
No symbol table is loaded.  Use the "file" command.
```

<!-- expect: wc -c < out/hello_mingw.exe => 266019 -->
<!-- expect: wc -c < out/hello_mingw-stripped.exe => 41984 -->

The file shrank from 266019 to 41984 bytes (this build; yours may differ with the toolchain's package version). Almost all of what was removed was `.debug_*` sections.

Three rules to carry forward:
1. **Windows software usually ships without symbols.** The PDB is yours only if you built the program or someone published it. The record inside the executable still tells you its **name** and, from the key, which build it was.
2. **A PDB for a different build does not load.** The GUID and the age are the test. Exercise 3 changes a byte of the source and shows the GUID change.
3. **A PDB name is evidence.** The path in the record is where the program was *linked*. Reading it can tell you about the build machine, which is why the challenge in section 19.10 asks for it.

## 19.7 Running a program under Wine (compatibility layer)

You can run the samples under Wine on this machine. [`winerun.sh`](winerun.sh) makes a *private* Wine prefix in `out/prefix` (the first call takes about half a minute) so that it never touches your own `~/.wine`. It prints what the program printed, and the exit status:

<!-- run[3]: ./winerun.sh out/symdemo.exe -->
```text
symdemo: checksum of "PE" is 2549
```

The status is 3 because the program exits with `add(1, 2)`. **This is Wine's result.** The same files, run natively on the Windows guest (*run on Windows 11 23H2, 10.0.22631*), print the same lines and give the same statuses:

<!-- listing: transcripts/windows-run.txt -->
```text
$ symdemo.exe
symdemo: checksum of "PE" is 2549
status 3
$ hello_mingw.exe
hello_mingw: 1 + 2 = 3
status 0
```

So for these programs Wine and Windows agree. (They need not for programs that use more of the system, and the later chapters say where they differ.) Wine's result is the one the test can reproduce without a guest. Wine implements `GetStdHandle`, `WriteFile` and `ExitProcess` itself, and it is not a safe place for hostile code (a Wine process is an ordinary Linux process with your rights). For *our* samples it is a convenient way to check that the program does what we think. Where Windows might differ, I say so in the chapter that uses it.

## 19.8 Your environment record

Keep this with every investigation (a copy is in [`environment-record.md`](environment-record.md)). The goal: someone with your note can rebuild your bench and expect your output.

```text
   Environment record                     date: ________   analyst: ________
   Host:      OS / version / hypervisor / version
   Guest:     Windows edition + build number + architecture; snapshot name; network mode
   Tools:     WinDbg version   x64dbg build   Sysinternals date   Ghidra version
   Symbols:   _NT_SYMBOL_PATH value; cache directory; symbol server reachable? yes/no
   Samples:   name, size, SHA-256, where it came from
   Notes:     anything that you changed after the snapshot
```

## 19.9 Guided exercises

Write your finding in a few lines, with the command that shows it, before you look at [the answers](../../exercises/solutions/README.md).

1. **What is it?** For `out/symdemo.exe`, `out/hello_mingw.exe` and `out/mystery18.exe`, fill a table: machine, PE32 or PE32+, subsystem, EXE or DLL, image base. Which two tools did you use, and do they agree?
2. **Which mitigations?** Compare the `DllCharacteristics` of the three files. Which bits differ, which tool sets which, and what does the difference say about how each file was linked?
3. **One byte of difference.** Copy `samples/symdemo.c`, change the banner text by one letter, build it into a different directory with the Makefile's commands, and compare the identity records of the two builds. Does `guidmatch.py` accept the *old* PDB for the *new* executable? What is the symbol-server key of each?
4. **Three views.** Run Ghidra on the three versions of `symdemo` (section 19.6.3). Which functions disappear without the PDB, and which survive in every version? Why does `entry` survive?
5. **Where did the names go?** Use `gdb` on `hello_mingw.exe` and `hello_mingw-stripped.exe`. What does `info line add` say for each, and which sections explain the difference in size?
6. **A guest with no network.** Write the QEMU option that gives a guest *no* network device and the one that gives it a restricted internal network, and use `netcheck.sh` to prove each is accepted. Then say in one sentence what is still possible for the guest in each case.

## 19.10 Independent challenge: `mystery18.exe`

`out/mystery18.exe` is yours; `samples/mystery18.c` is the answer key and what the checker compares with. Without running it, write a one-page report (use the template of section 19.8 for the environment) answering: what machine and subsystem is it; which DLLs and which functions does it import; which of the mitigation bits are set and not set, and what does that make *you* suspect about how it was built; what is the **name of its PDB, exactly as the linker recorded it**, what could you tell about the build machine from it, and what is the symbol-server key; and is there a PDB next to it that matches? Then read the source and mark what you got wrong.

## 19.11 Documentation exercise

1. In Microsoft's *PE Format* document find the table of **DLL characteristics** and look up the meaning of the bit `0x8000`. Verify, with `pe_info.py` and `llvm-readobj`, which of the three files have it.
2. In the same document find the layout of the **CodeView debug directory** record (the `RSDS` signature). Confirm, by reading the bytes with `xxd`, where in `out/symdemo.exe` the signature and the PDB path are, and which field is the age.
3. In the Debugging Tools for Windows documentation find the format of a **symbol-server path** (`srv*cache*server`) and of the stored file's key. Compare it with section 19.6.2.

## 19.12 Summary

- Part IV's bench has two halves: a real Windows guest (WinDbg's `cdb` and native runs here, recorded in `transcripts/`) and a Linux half that reads and cross-builds PE files (run and checked here). Wine is a third thing: a compatibility layer, labelled as such.
- A guest is a disposable base with snapshots, an isolated or absent network, no shared folders, and a written environment record.
- A PE file declares its machine, subsystem, base and mitigation bits in headers you can read without running it; its imports are the program's interface with the system.
- Symbols live in a PDB beside the file (or as DWARF inside it). The image's debug directory holds the GUID, age and name that identify the PDB; a symbol server stores files under a key built from them.
- A stripped or symbol-less PE is read with the techniques of Part I; names come back only from a matching PDB.

**What to carry forward.** Chapter 20 debugs a Windows program (GDB under Wine, with WinDbg's commands from documentation) and reads the `.pdata` unwind tables. Chapter 21 follows the Windows API layers (`KERNEL32`, `KERNELBASE`, `NTDLL`) using the imports method of section 19.5. The environment record is the first page of every investigation report in Parts V to VII.

## 19.13 The commands behind the pinned output

`make` builds everything in `out/`; `make windows` re-captures `transcripts/` on a Windows guest you provide: set `WINSSH` (a program that runs one `cmd.exe` command line on the guest, e.g. a small wrapper around `ssh`), `WINSCP` (the same for `scp`) and `WINDEST` (`user@host`); nothing about the guest is stored in the repository, and everything the capture creates lives in `C:\book2\ch18` on it. `make test` runs the exercise checker ([`check_ch19.py`](../../exercises/solutions/ch19/check_ch19.py)) and the prose check; `make readme` regenerates this file from `README.tmpl.md`. Pinned versions: clang 21.1.8 and `lld-link` 21.1.8 (`x86_64-pc-windows-msvc`), MinGW-w64 gcc 13-win32, Wine 10.0, QEMU 10.2.1, Ghidra 12.2. Edit the template, not the README: the README is generated.
