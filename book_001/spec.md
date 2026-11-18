# Assembly-First Programming — Project Specification


**Status:** Draft / discussion baseline  
**Working title:** Assembly-First Programming  
**Primary deliverables:** Beginner textbook, public GitHub example repository, chapter exercises, deliberately broken programs, buildable projects, and reference material.

## 1. Purpose

Teach programming from first principles using x86-64 assembly as the initial language, not because readers should write all future software in assembly, but because explicit control over registers, memory, instructions, and interfaces builds a transferable mental model. Teach systematic debugging, reading documentation, and independent reasoning. Finish with concise introductions to unfamiliar execution environments.

## 2. Intended readers

- **Primary:** People with no previous programming experience.
- **Secondary:** High-level-language programmers who have never worked at the machine/ABI level.
- Assume basic computer use, but **not** knowledge of variables, loops, pointers, compilers, linking, data structures, binary arithmetic, or hardware manuals.
- Define new terminology before relying on it; make examples accessible without diluting technical accuracy.

## 3. Learning objectives

A successful reader can:

1. Build and run a small x86-64 Linux assembly program with `llvm-mc` and Make.
2. Explain machine instructions, registers, flags, memory, pointers, stack, and common data layouts. Represent and convert numbers in binary, octal, decimal, and hexadecimal, by hand (formulas and regrouping) and in code, and do basic arithmetic in hex.
3. Implement arithmetic, branches, loops, functions, input/output, and basic algorithms.
4. Implement and compare arrays, records, stacks, queues, dynamic arrays, and linked lists.
5. Explain Linux system calls versus ordinary function calls, and identify relevant ABIs.
6. Debug incorrect results, crashes, and interface violations using LLDB (or GDB) and inspection tools.
7. Read primary technical documentation and use it to solve bounded, unfamiliar problems.
8. Understand object files, linking, ELF, and bidirectional C FFI: call C from assembly and assembly from C using the System V AMD64 ABI.
9. Read compiler-generated x86-64 assembly, compare optimization levels, recognize Intel versus AT&T syntax, and distinguish linker maps from assembler listings.
10. Optionally port a small assembly CLI program to Windows using documented Win32 DLL APIs and explain Microsoft x64 ABI and PE/COFF differences.
11. Adapt known programming concepts to BIOS, UEFI, AVR Arduino, and RISC-V environments using manuals and toolchain documentation.

## 4. Scope and non-goals

### In scope

- Linux x86-64 as the main environment; WSL as the recommended Windows route; a virtual machine for everything else: VirtualBox (Intel Macs, or any x86-64 host that prefers a VM) and UTM/QEMU x86-64 *system* emulation for Apple Silicon and other ARM computers (full emulated environment, not user-mode emulation).
- The LLVM assembler `llvm-mc` with Intel syntax (`.intel_syntax noprefix`); NASM is acknowledged, and an appendix converts its syntax and compares the assemblers; simple, self-contained GNU Makefiles.
- Linux command-line tools, binutils and the LLVM binary tools (`llvm-objdump`, `llvm-objcopy`, `llvm-nm`), LLDB (the primary debugger) and GDB (the alternative), `strace` and `ltrace` for observing system and library calls, GCC or Clang for C interop/compiler inspection, manual pages, and official technical references.
- C FFI in both directions, compiler output inspection, optional linker-map/assembler-listing analysis, and an optional native Windows CLI interoperability project.
- An evolving CLI Old-School Essentials (OSE) character sheet/manager.
- Progressive challenges, documentation-reading tasks, and deliberately introduced bugs.
- Short capstone chapters for BIOS, UEFI, Arduino Uno R3/ATmega328P, and RISC-V/QEMU.

### Out of scope

- Training readers to write all production applications in assembly.
- Exhaustive x86 instruction-set coverage or an assembler reference replacement.
- A complete OSE rules engine, graphical interface, or networked character manager.
- An operating-system development textbook: no required kernel, filesystem, paging subsystem, bootloader framework, or driver stack.
- A complete embedded-systems or electronics textbook.
- Extensive performance optimization before correctness and comprehension.
- Windows as a required development environment, direct Windows syscall programming, or undocumented Native API dependencies.

## 5. Curriculum design requirements

**R1 — Early success:** Run a minimal executable near the start, then progressively explain previously unfamiliar machinery. Avoid a long architecture prerequisite dump.

**R2 — Progressive disclosure:** Teach one new conceptual burden at a time. Explicitly identify temporary boilerplate and revisit it later.

**R3 — Executable examples:** Every substantive code sample must have a reproducible build/run path, with expected output and assumptions.

**R4 — Tool consistency:** Use the LLVM tool chain (`llvm-mc`, `llvm-objdump`, `llvm-objcopy`, `clang`, LLDB) with the GNU linker `ld`, and simple Makefiles, for the main x86-64 Linux curriculum. One LLVM build with all backends serves every target in the book, which is why LLVM was chosen over per-target GNU builds. Introduce alternate toolchains only when a target requires them.

**R5 — Reasoning-based exercises:** End-of-chapter tasks should challenge readers but be solvable using taught concepts plus clearly signposted documentation. Never depend on unexplained tricks.

**R6 — Debugging throughout:** Introduce LLDB early (GDB commands given alongside) and revisit it. Include logic bugs, runtime failures, and interface/ABI errors. Require a root-cause explanation, not only corrected code.

**R7 — Documentation literacy:** Teach manual sections, finding authoritative references, interpreting signatures/diagrams, and verifying assumptions through experiments. Include a dedicated documentation chapter.

**R8 — Independence gradient:** Move from complete walkthroughs to partial implementations to requirements-and-references-only capstones.

**R9 — Transfer:** Regularly connect assembly concepts to C, Zig, Rust, and high-level languages without assuming readers know those languages.

**R10 — Interoperability and generated code:** Teach bidirectional assembly/C linking and calling, including ABI register/stack obligations. Show how to obtain and read compiler-generated assembly at more than one optimization level. Offer linker map files and NASM listings as an optional investigation; do not make them a core prerequisite. Offer an optional native Windows CLI exercise to reinforce that DLL/API calls are ABI-level interoperability and platform conventions differ.

**R11 — Safety and accuracy:** Distinguish instruction set, assembler syntax, ABI, OS services, firmware services, and direct hardware access. Explain undefined/unsafe behavior where relevant; avoid misleading simplifications.

**R13 — Verified language comparisons:** Every claim in a chapter's *Transfer* section (or anywhere else) about how an idea looks in another language (C, Rust, Zig, Python, ...) must be backed by source that was **built and run**. The source lives in `reference/language-checks/` (or a chapter's own `languages/` directory), the recorded output in `results.txt`, and the tested versions are stated. A claim about a language that is not installed, or that cannot be checked, is left out. Where a language's syntax changes between editions or versions (as Rust's `#[unsafe(no_mangle)]` does), the book uses a form that works across them or says which version it needs.

**R12 — Cited sources at first use:** The first time a chapter uses a system call, instruction, assembler directive, tool, or ABI rule, it points readers to an authoritative place to look it up (local `man` page and/or primary online reference), using a consistent "Look it up" callout. **Official documentation MUST be cited when it exists**; it may never be replaced by a blog, tutorial, or third-party mirror. Blogs and tutorials may be cited where no official documentation covers the point, and are labeled as such. Link targets and section numbers are verified, `make check-links` passes, and `reference/resources.md` collects the sources and states this policy.

**R14 — Number bases:** Chapter 3 teaches binary, octal, decimal, and hexadecimal with the formulas and algorithms for converting between every pair (positional sum and Horner's rule, repeated division, and regrouping bits for the power-of-two bases) and with arithmetic in hex, because debugging and reading compiler output depend on it. The code is introduced **once**, for a single chosen base (hexadecimal): Chapter 10 walks through a program that converts decimal → hex and hex → decimal. Programs for the other bases and pairs are an independent challenge (with tested solutions), not a walkthrough. Appendix F holds the ASCII and extended-ASCII tables.

**R15 — Coverage review:** Compare the chapter list against at least one established introductory assembly book (topics only; never copy text, examples, or programs) and record what is covered, added, deliberately omitted, or deferred in `reference/coverage-gaps.md`. Every added topic comes with a program that was built and run, preferably one that checks itself (exit status 0 when every value is right) or has a recorded expected output.

**R16 — Tested prose:** What a chapter says about the code must be checked by a program. Code listings shown in the text are pinned to the lines of the file they came from (`<!-- listing: FILE:A-B -->`), shown program output to the command that prints it (`<!-- run: COMMAND -->`), and quoted numbers to a command that reproduces them (`<!-- expect: COMMAND => TEXT -->`). `tools/check_prose.py` runs these checks; each chapter's Makefile has a `prose` target and its `test` target ends with it. Machine-dependent values (timings, addresses, process numbers) are not pinned: the text says they come from one run. When the text and the machine disagree, the text is fixed.

**R17 — Every exercise has a solution in the repository:** Every guided exercise, independent challenge, documentation exercise and broken program has verified example code or a verified written answer under `exercises/solutions/` or `debugging/`, listed in `exercises/solutions/README.md`, with a checker script where the answer is code. `python3 -I tools/check_prose.py --only-exercises` reports any gap, and `tools/run_tests.sh` fails on one.

**R18 — Data structures are drawn:** A chapter that introduces a data structure shows its memory layout (offsets and sizes), every core operation step by step (before and after), and, where it helps, a histogram or table taken from a real run, all as ASCII diagrams in the text (at most 100 columns). Each structure also has a Python model, a fuzz test against it, and a control (a planted bug the test must catch).

## 6. Primary technical baseline

| Area | Decision |
|---|---|
| Main architecture | x86-64 |
| Main operating system | Linux |
| Windows support | WSL running Linux userland |
| Assembler | `llvm-mc`, Intel syntax (`-filetype=obj -triple=x86_64-linux-gnu -g`) |
| Build system | Small GNU Makefiles |
| Link/debug/inspection | GNU `ld`, binutils and LLVM tools, LLDB (primary) and GDB, `readelf`, `objdump`/`llvm-objdump`, `nm`; optional linker maps and `llvm-mc --show-encoding` listings |
| C interoperability and compiler output | GCC or Clang; C source compiled to objects or assembly (`-S`), with optimization comparisons |
| Primary userspace ABI | System V AMD64 |
| Kernel interface | Linux x86-64 syscall ABI, taught as distinct from function calls |
| Program format | ELF for main curriculum |
| Main interface | Terminal/CLI |
| Optional Windows project | `llvm-mc -triple=x86_64-pc-windows-msvc` (COFF output confirmed), PE/COFF, documented Win32 APIs, Microsoft x64 ABI; LLVM installed from the official release archive together with Visual Studio's Windows SDK and C/C++ headers and runtime (needed for C anyway); link command to be tested in Chapter 25 |

Pin and test a supported distribution/toolchain baseline before publication. Document any architecture-specific commands, output variability, and compatibility assumptions.

## 7. Central project: OSE character manager

### Goal

A progressively constructed command-line character sheet/manager for Old-School Essentials, used to teach general programming. Start with hardcoded output; eventually support interactive editing, dice rolls, multiple records, and persistence.

### Proposed features by progression

1. Display fixed character data and ability scores.
2. Calculate and display ability-score modifiers.
3. Present a menu, accept and validate input.
4. Implement strings, field editing, functions, and dice rolling.
5. Represent characters with documented record layouts and pointers.
6. Manage multiple records and search/select a character.
7. Save/load characters in a simple, explicitly specified format.
8. Handle errors, test behavior, and document design choices.

### Boundaries

- Prioritize understandable implementation over comprehensive game mechanics.
- Use an explicitly chosen OSE edition/rules baseline and label any simplified rules.
- Review licensing/attribution requirements before distributing game-specific content, logos, or copied tables.
- Allow independent exercises unrelated to OSE when better for a concept.

## 8. C FFI and compiler-inspection chapter

- Place after ELF, symbols, relocations, and linking, before the completed OSE CLI audit.
- Explain the distinction between Linux system calls and the System V AMD64 userspace function ABI.
- Demonstrate **both directions**: assembly calling a C function (including a simple libc call), and C calling an assembly function.
- Cover argument registers, return values, stack alignment, caller/callee-saved registers, external/global symbols, and the relevant special considerations for variadic functions.
- Assume no previous C knowledge: supply and explain tiny C examples rather than relying on an existing C course.
- Generate compiler assembly using GCC or Clang (`-S`) and compare unoptimized (`-O0`) and optimized (`-O2`) results. Show Intel and AT&T notation without conflating syntax with ISA. Note that compiler output varies with versions and flags.
- Inspect mixed-language object files and executables using `objdump`, `readelf`, and `nm`.
- **Optional end-of-chapter bonus:** create a linker map (`-Wl,-Map=program.map` with a GCC-driven link), identify sections and symbols, and compare it to an assembler listing (`llvm-mc --show-encoding`). Explain that the map reflects link-time layout while the listing reflects assembly of source.
- Include a deliberately broken ABI example (e.g., stack misalignment or clobbered callee-saved register) with a guided debugger investigation.

### Optional Chapter 25 capstone — Native Windows CLI

- **Goal:** Build a native x86-64 Windows console greeting program that prompts for a name, reads standard input, and prints a personalized response. This is an optional end-of-chapter exercise, not a second primary platform or a new required chapter.
- **Tools:** `llvm-mc` targeting `x86_64-pc-windows-msvc`, an LLVM or Microsoft PE/COFF linker, and import libraries from the Windows SDK (installed with Visual Studio, which also supplies the C/C++ headers and runtime that Chapter 25's C work needs); build/run on Windows, or cross-build on Linux and optionally test under Wine. Document commands for the selected tested toolchain.
- **Setting up a C environment on Windows (suggested in Chapter 25):** recommend **MSYS2** (its official docs suggest the `UCRT64` environment, GCC-based, if unsure; `CLANG64` provides LLVM/Clang) or **LLVM/Clang** installed from the official LLVM releases. Cite the MSYS2 and LLVM official documentation. Readers on WSL do not need either; they already have GCC and Clang on Linux (Chapter 2, Appendix A).
- **APIs:** Use documented Win32 functions such as `GetStdHandle`, `ReadFile`, `WriteFile`, and `ExitProcess`; explain DLL imports and import libraries. Distinguish `kernel32.dll` and `KernelBase.dll` from the `System32` directory. Explain `ntdll.dll` as a lower-level Native API and syscall-stub layer, not the recommended interface for this exercise. Avoid direct Windows syscalls and hard-coded syscall numbers because they are not a stable supported application interface.
- **ABI comparison:** Contrast Microsoft x64 with System V AMD64: RCX/RDX/R8/R9 versus RDI/RSI/RDX/RCX/R8/R9 for integer/pointer arguments, 32-byte caller-allocated shadow space, stack alignment, register preservation, and error-handling conventions. Compare PE/COFF to ELF.
- **Input correctness:** Bound input to the allocated buffer, handle byte counts and errors, and address console line endings; do not assume null-terminated input from `ReadFile`.
- **Stretch:** Compile a tiny Windows C example, inspect compiler-generated assembly, and compare calls, prologues, and stack usage with the assembly implementation.
- **References:** Official Microsoft x64 calling convention, Win32 API reference, and PE/COFF specification. Students should research documented function signatures and linking behavior rather than receive a full solution.
- **Scope:** Do not require a Windows installation for completing the book; keep the mainline curriculum Linux/WSL.


## 9. Capstone environments

### BIOS (legacy x86)

- Teach real mode, segmented addressing, boot-sector constraints, boot signature, and BIOS interrupt services. Toolchain confirmed: `.code16`, `llvm-mc -triple=i686-none-elf`, and `ld -m elf_i386 -Ttext=0x7c00 --oformat binary` (or `llvm-objcopy -O binary`) produce a correct 512-byte boot sector.
- Main program: bootable interactive text interface using BIOS text and keyboard input, tested in QEMU.
- Optional stretch: load a small fixed-location second stage or read a disk sector.
- Stop before kernel development, filesystems, paging, or a full bootloader architecture.
- Note that legacy BIOS differs from UEFI and CSM compatibility booting.

### UEFI (x86-64)

- Teach firmware services, PE/COFF, UEFI ABI, and the difference from Linux userspace and truly bare-metal execution.
- Main program: firmware information display, tested with QEMU/OVMF; optional real-hardware execution and memory-map inspection.
- Make any real-hardware testing optional and non-destructive.

### Arduino (AVR)

- Fix target to **Arduino Uno R3 with ATmega328P** so instructions and register addresses are unambiguous.
- Introduce the AVR instruction set, suitable assembler/AVR toolchain, flashing workflow, and datasheet register maps.
- Main program: button-controlled reaction timer with LED indication and serial output; optional interrupt extension.
- Include wiring, power, and safety notes; use the LLVM AVR backend (`llvm-mc -triple=avr`) if it is tested to work, otherwise the AVR GNU or avr-gcc toolchain; do not assume x86 syntax carries over.

### RISC-V (QEMU)

- Fix a specific RV64 architecture/profile and QEMU `virt` machine configuration before authoring examples.
- Introduce RISC-V assembly, calling convention, linker scripts, and memory-mapped UART.
- Main program: minimal bare-metal serial command interface, run in QEMU.
- Provide primary ISA, ABI, and QEMU references; use the LLVM RISC-V backend (`llvm-mc -triple=riscv64`); do not assume x86 syntax carries over.

## 10. Chapter content contract

Every chapter should include, where appropriate:

1. Learning objectives and prerequisites.
2. Brief conceptual introduction and precise definitions.
3. Annotated, buildable example with expected results.
4. Observation step (debugger, memory/register diagram, or inspection tool).
5. Guided exercise and independent challenge.
6. Deliberately broken example with a diagnostic task and root-cause write-up.
7. Documentation exercise with authoritative references, plus a "Look it up" callout at the first use of each new system call, instruction, directive, or tool.
8. OSE milestone or an explicit note that this chapter is independent.
9. Summary and a short transfer-to-other-languages reflection, with every comparison verified by running real code (R13).

Not every chapter needs an artificial bug or project change; use the pattern where pedagogically useful. Solutions should explain reasoning and common mistakes, not just paste final code.

## 11. Repository layout (proposed)

```text
assembly-first/
├── README.md
├── outlines/            (book_001.md is this book's outline; book_002.md and book_003.md outline the follow-up books)
├── spec.md
├── book/
├── chapters/
│   ├── 01-what-is-a-program/
│   ├── 02-first-executable/
│   └── ...
├── exercises/
├── debugging/
│   ├── broken/
│   └── solutions/
├── projects/
│   └── ose-character-manager/
├── reference/
└── appendices/
```

The short capstone chapters (BIOS, UEFI, Arduino, RISC-V) are ordinary chapters, 27 to 30, in `chapters/`.

Each chapter should be independently navigable. Keep exercise solutions out of the immediate student path; clearly mark spoilers. Include build instructions and target assumptions in relevant directories.

## 12. Quality and acceptance criteria

- **Beginner path:** A reader with no prior programming knowledge can follow the first chapters without unintroduced concepts.
- **Reproducibility:** All mainline examples build on the documented Linux toolchain; Make targets and commands are tested.
- **Debugging:** Every intentional defect has a reproducible symptom, diagnostic method, explanation, and verified correction.
- **Exercises:** Every required task has a documented path to a solution using covered material and referenced documentation.
- **Project:** The final OSE CLI demonstrates core programming concepts, handles invalid input gracefully, and has repeatable tests.
- **FFI and compiler inspection:** Both assembly-to-C and C-to-assembly examples build and run; students can explain ABI obligations and inspect generated code. Linker map and assembler listing exercises remain optional. The optional Windows CLI builds with the documented PE/COFF toolchain, uses supported Win32 APIs, and demonstrates the Microsoft x64 ABI without direct syscalls.
- **Portability of ideas:** Capstones identify exactly what changes between environments (ISA, syntax, ABI, executable format, I/O, tooling).
- **Hardware optionality:** Linux and QEMU suffice for the core curriculum and firmware/RISC-V demonstrations; physical Arduino hardware is needed for the hands-on Arduino project, with optional simulation where feasible.
- **Editorial quality:** Technical terminology is consistent, code and prose agree, diagrams are legible, and links point to primary references where possible.

## 13. Open decisions

1. Final title, voice, and publication format (Markdown-first, print/PDF, web, or combinations).
2. Exact chapter count and whether documentation/debugging receive earlier standalone chapters.
3. OSE rules edition, feature limits, attribution, and whether example character data should be entirely original.
4. Save-file format (simple text versus binary, with tradeoffs taught explicitly).
5. Standard Linux distribution/toolchain versions and continuous-integration strategy.
6. BIOS stretch exercise: disk-sector read only, or a tiny second stage.
7. UEFI build method and toolchain, chosen to minimize setup complexity.
8. AVR assembler and flashing workflow; required parts list for the reaction timer.
9. Exact RISC-V ISA extensions, firmware/boot path, and UART assumptions under QEMU.
10. Tested Windows cross-compilation/linking and Wine or native execution instructions for the optional Chapter 25 project.
11. Exercise solution publication policy (same repository, separate branch, or delayed release).

## 14. Guiding principle

**Start by teaching readers to execute instructions. End by giving them the confidence to read an unfamiliar technical manual and figure out how to program a new machine.**
