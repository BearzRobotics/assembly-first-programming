# Assembly-First Programming — Book Outline


> Working title. A beginner-oriented introduction to programming and computer fundamentals through x86-64 Linux assembly, culminating in short cross-environment chapters.

## Audience and outcomes

For complete beginners and programmers who know a high-level language but lack machine-level understanding. By the end, readers should be able to reason about registers, memory, control flow, data structures, operating-system interfaces, executable formats, and unfamiliar hardware documentation; debug their own code; and transfer those skills to C, Zig, Rust, and other languages.

## Part I — First Contact with the Machine

1. **What Is a Program?** CPU, instructions, memory, the fetch/decode/execute model, and what an operating system provides. Introduce concepts briefly rather than front-loading architecture.
2. **Set Up and Run Your First Program.** Linux as the target; Windows readers use WSL. Install llvm-mc, Make, linker/binutils, and LLDB. Assemble, link, run, and inspect a tiny executable using a simple Makefile.
3. **Numbers and Bits.** Binary, octal, hexadecimal, and decimal with the formulas for converting between every pair; arithmetic in hex; signed/unsigned integers, widths, two's complement, overflow, and endianness. Explore values in registers and memory.
4. **Registers, Memory, and Instructions.** x86-64 general-purpose registers, operands, addressing, loads/stores, and basic arithmetic. Begin ability-score calculations.

## Part II — Learning to Program

5. **Decisions and Flags.** Comparisons, conditional jumps, boolean logic, and OSE ability-score modifiers.
6. **Loops and Repetition.** Counters, loop invariants, and a menu skeleton. Step through loops in GDB; diagnose an off-by-one bug.
7. **Arrays and Memory Layout.** Contiguous data, indexing, bounds, and six ability scores.
8. **Text and Strings.** Bytes, ASCII, UTF-8 boundaries, zero termination versus length-prefixed buffers, printing a character sheet.
9. **Functions and the Stack.** Calls, returns, stack frames, register preservation, System V AMD64 calling convention; refactor the program.
10. **Interactive Input and Validation.** Reading input, parsing numbers, rejecting invalid choices, editing character details. Walkthrough: a decimal ↔ hexadecimal converter; challenge: binary, octal, and every other pair.
11. **Randomness and Dice.** Linux randomness interfaces, mapping random values to dice rolls, avoiding modulo bias; generate 3d6 ability scores.

## Part III — Building Abstractions

12. **Records and Structures.** Field offsets, alignment, character records, passing pointers.
13. **Algorithms and Complexity.** Linear search, comparisons, sorting basics, correctness and cost; find characters by name.
14. **Dynamic Memory.** Memory allocation interfaces, ownership conventions, lifetime, errors, and growing storage.
15. **Data Structures.** Implement a stack, queue, dynamic array, and linked list; discuss tradeoffs and use a collection for characters.
16. **Data-Oriented Design.** Design around the data's access pattern, not the objects' names: array of structures versus structure of arrays, hot/cold splitting, processing in bulk, "state by where it lives" instead of flags; the cache line as the unit of memory cost; measure with `perf stat`, and see why a structure of arrays also lets SSE2 add four numbers per instruction. The OSE party is the running example: it becomes a hybrid (columns in memory, records at the edges; `lib/party.inc`, stage `ch16-columns`, and the finished program), and the end-of-book challenge in Chapter 26 is to take it all the way, with a worked solution in `example-dod/`. Zig's `MultiArrayList` is this layout as a standard-library type.
17. **Hash Tables.** FNV-1a, slots and a power-of-two mask, linear probing, load factor and growth (rehash from the stored hash), deletion by backward shift against tombstones (measured), what a bad hash costs, the table as an *index* into columns (set and map; `retarget` after a swap-remove, `shift` after an ordered remove), cache-line cost, `std.HashMap`/`ArrayHashMap`, Rust's `HashMap`, Python's `dict`. OSE: a hash index on the names (stage `ch17-hashindex`).
18. **Trees and Heaps.** Nodes in an array with indices as links: a binary search tree (insert, search, delete in three cases, in-order walk recursively and with an explicit stack, the cost of recursion measured), why the order of insertion decides the shape (height 10 against 1,023 for the same 1,023 keys), balancing described (AVL rotation; B-trees and treaps in other languages); the binary heap in an array (sift-up, sift-down, heapify in O(n), heapsort), the priority queue and why priority and payload are compared as one 64-bit number. OSE: `i` initiative order from a priority queue, `n` alphabetical names from a search tree with a comparator that reads the name column (stage `ch18-initiative`).
19. **Allocators as Data Structures.** Allocation is a decision about lifetime and size, not a source of bytes. The arena (bump allocator: alignment rounding, marks, release, reset, trim), the pool (equal slots, a free list threaded through the free slots), and generational handles (index + generation, odd = in use, so a stale handle or a double free is detected and a handle survives the pool growing); measured against Chapter 14's heap (20,000 objects: 20,000 / 1 / 28 mmap calls). OSE: the removed characters live in a pool referred to by handles, listings are built in a scratch arena reset after every command; new commands g and k. Zig's ArenaAllocator / FixedBufferAllocator / MemoryPool / DebugAllocator, C's obstack, Rust's Vec-as-arena and slotmap idea.
20. **Sorting, Searching, and Bitsets.** Quicksort (pivot choice, median of three, the worst case measured, recursion into the smaller side), merge sort and stability (sorting by two keys), counting and radix sort, comparison callbacks and what an indirect call costs, argsort (sort a view of the columns, leave the data), `lower_bound`/`upper_bound`, and the bitset (`bt`, `bts`, `popcnt`, `tzcnt`, whole-word set operations, insert and remove a bit across words). OSE: order the party by any column, mark characters (stage `ch20-sorted-views`).
21. **Files and Persistence.** Linux file descriptors, reading/writing, partial I/O (observe it with `strace`), a documented save format, save/load character records.

## Part IV — Seeing and Fixing What Happens

22. **Debugging Systematically.** LLDB (with GDB equivalents): breakpoints, watchpoints, command files, stepping, inspecting registers/stack/memory, core dumps, and hypotheses; `strace` as a first-look tool for what a program asks the kernel (and GDB's `catch syscall`). Revisit deliberately broken examples from earlier chapters.
23. **Documentation as a Programming Skill.** `man` sections, reading an Intel manual entry, headers for constants, testing doubtful documentation by experiment, writing a manual page and a README that a test keeps true, LLVM and GNU assembler manuals, Intel manuals, Linux syscall references, ABI documentation, GNU Make documentation; find answers without a walkthrough.
24. **Object Files, Linking, and Executables.** ELF, symbols, relocations, sections, static versus dynamic linking, `readelf` and `objdump`.
25. **C Foreign Function Interface (FFI) and Compiler Output.** Contrast Linux syscall ABI with the System V AMD64 function-call ABI. Call libc functions from assembly; expose assembly functions to C; link mixed-language objects; handle arguments, return values, callee-saved registers, stack alignment, and variadic-call requirements. Compile small C examples with GCC or Clang using `-S`, `-O0`, and `-O2`; use `ltrace` to watch the library calls and `strace` for the system calls underneath; compare generated assembly with handwritten `llvm-mc` code, and introduce AT&T versus Intel syntax. Use `objdump`, `readelf`, and `nm` to inspect symbols and code. Optional bonus: generate and interpret a linker map file (`-Wl,-Map=program.map`) and an assembler listing (`llvm-mc --show-encoding`), explaining their different purposes. **Optional end-of-chapter Windows CLI project:** use `llvm-mc -triple=x86_64-pc-windows-msvc` and documented Win32 APIs imported from DLLs to build a greeting program that reads a name from standard input and writes a greeting. Compare the Microsoft x64 ABI (argument registers, shadow space, stack alignment, preserved registers) and PE/COFF linking with Linux System V AMD64 and ELF. Clarify that `System32` is a directory, not `system32.dll`; `kernel32.dll`/`KernelBase.dll` are typical Win32 API entry points, while `ntdll.dll` exposes lower-level Native APIs and syscall stubs; direct Windows syscalls are not a supported stable application interface. Cross-build with LLVM (`llvm-dlltool`, `lld-link`) and test using Wine, or build/run on Windows; no Windows installation required for core curriculum. For readers who want a C environment on Windows itself, suggest **MSYS2** (UCRT64 or CLANG64 environment) or **LLVM/Clang** from the official LLVM releases, citing their official documentation.
    *Planned contents, from the coverage review (`reference/coverage-gaps.md`):* the C runtime's own `_start` and `main(argc, argv)` (Chapter 10 shows the raw stack layout); `puts` and `printf` from assembly (variadic call: `al` = number of vector registers used, 16-byte stack alignment); `fgets`, `scanf`, and `sscanf` for input; `rand`/`srand` and `time`/`localtime`/`strftime` (the `time_t` and `struct tm` layouts as records, Chapter 12); `fopen`/`fgets`/`fprintf`/`fclose` as the library layer over the system calls; calling through a function pointer held in a register (`call rax`); reading AT&T output from `gcc -S` (Appendix B §B.9); building the pieces into a library of procedures. Verify each against real compiler output and the C library's man pages.
26. **Finish and Audit the OSE CLI.** Refactor, test, document, handle invalid inputs, and explain the program's memory and control flow.

## Part V — Beyond Linux (short capstone chapters)

27. **Legacy BIOS: A Bootable Interactive Program.** Real mode and why the CPU starts there; 16-bit registers and the `eax`-style 32-bit overrides; segmented addressing (a 20-bit address from a segment and an offset: segment × 16 + offset) and the real-mode flat and segmented models; what protected mode forbids (direct hardware and BIOS access) and why Linux programs never saw it; segmentation, boot-sector layout/signature, BIOS text output (`INT 10h`) and keyboard input (`INT 16h`), flat binary from `llvm-mc` and `ld`, QEMU. Optional stretch: read a disk sector or load a fixed-location second-stage program. Do not build a kernel or filesystem.
28. **UEFI: A Modern Firmware Application.** UEFI x86-64 environment, the PE32+ file, the Microsoft x64 convention (shadow space), the System Table and protocols as tables of function pointers, UCS-2 and CR LF, the memory map and `GetMemoryMap`'s five arguments, keys (event + `ReadKeyStroke`, Backspace as a scan code), `ResetSystem`; OVMF/QEMU with a FAT directory as the disk and the serial port as the console; the firmware's exception report. Programs: hello, a firmware-information utility, the OSE modifier. Not tested: real hardware, Secure Boot. C, Rust, Zig builds. Optional end: no `ExitBootServices` loader (described, not built).
29. **Arduino Uno R3: Physical Input and Output.** The ATmega328P as the smallest computer in the book: flash, SRAM and I/O registers as three address spaces (`lpm`, `lds`/`sts`, `in`/`out`/`sbi`), the register file and X/Y/Z, `SREG`, cycle counts you can add up; the datasheet's register summary as the thing to read; ports (`DDRx`/`PORTx`/`PINx`, the pull-up, toggling through `PINx`), the USART at 9600 baud, Timer/Counter1 in CTC mode as a 1 ms tick, the vector table and an interrupt routine (save `SREG`, `reti`, the atomic 16-bit read); a button-controlled reaction timer with serial reporting; tested in simavr (a scripted `sim/simrun`: exact time, pressed buttons, serial bytes) and QEMU (serial and timers), compared with avr-gcc's output for the same code; `avrdude` shown but not run. Assembled with `llvm-mc`, linked with `ld.lld`, HEX by `llvm-objcopy`.
30. **RISC-V in QEMU.** RV64 and QEMU `virt`: registers and ABI names, the six formats (decoded by hand and by script), `lui`/`addi`/`auipc`, no flags (compare-and-branch, `slt`), the calling convention and stack frames, a linker script, `-bios none` versus OpenSBI and SBI calls, the NS16550 UART by polling, memory-mapped I/O (a read that changes the device), a serial command interface with a trap handler (`mtvec`, `mcause`, `mepc`, `mtval`, `mret`), an optional timer interrupt (`mtimecmp`, `mscratch`), LLDB on QEMU's gdb stub, division by zero without a trap, and the same program in C and Zig (`-mcmodel=medany`).
31. **Where to Go Next.** The six questions for any new machine (unit of execution and entry, registers, memory map, I/O and stopping, calling convention, tools and manual), answered side by side for x86-64 Linux, UEFI, AVR and RISC-V and checked against the programs of Chapters 2, 28, 29 and 30; the same function as bytes on six instruction sets; a worked example on a machine the book never touched (AArch64: assembled and disassembled, not run); reading a manual as a skill; inline assembly, struct layout, calling assembly, and the standard-library data structures in C, Rust and Zig; five projects the book prepares for.

## Appendices

- A. Linux/WSL installation and troubleshooting; architecture/toolchain version notes.
- B. Instruction and directive quick reference (llvm-mc); Intel versus AT&T notation; converting from NASM; comparing assemblers.
- F. ASCII and extended ASCII tables.
- C. x86-64 register, flags, stack, and calling-convention reference.
- D. Linux system calls, errors, and manual-page navigation.
- E. Makefile, compiler inspection (`-S`, `-O0`, `-O2`), debugger, linker map, and assembler listing reference; optional Windows x64 ABI and Win32 API quick reference.
- F. Binary/hex, bit operations, ASCII/UTF-8, and endianness reference.
- G. Firmware and hardware references: BIOS, UEFI, ATmega328P datasheet, RISC-V specifications, QEMU documentation.
- H. Solutions/hints policy and troubleshooting checklist.

## Repeating chapter pattern

1. Motivation and explicit prerequisites.
2. One concept at a time with diagrams and runnable examples.
3. Build/run/observe, including register or memory inspection when useful.
4. Guided exercise.
5. Independent challenge solvable from chapter material and cited documentation.
6. Intentional bug investigation with a written explanation of the root cause.
7. Documentation lookup and short reflection on transfer to higher-level languages.
8. Optional OSE character-manager milestone; not every chapter must modify the application.

## Project checkpoints

- **A:** Print a fixed character sheet with six ability scores.
- **B:** Interactive menu, ability modifiers, input validation.
- **C:** Generate dice rolls, edit fields, and separate code into functions.
- **D:** Store and select multiple character records using documented layouts.
- **E:** Save/load, handle errors, and deliver a tested CLI application.

For Chapter 25, use minimal original C functions and assembly counterparts; keep C syntax explanations self-contained for first-time programmers. The linker-map/listing investigation and native Windows CLI project are optional, not prerequisites for the capstones. The Windows exercise should be self-contained, use documented APIs such as `GetStdHandle`, `ReadFile`, `WriteFile`, and `ExitProcess`, and provide links to official Microsoft x64 ABI, Win32 API, and PE/COFF documentation.

The OSE application is an educational example, not a promise of complete rules coverage. Specify the chosen OSE rules edition and verify any reproduced rules/text licensing before publication.
