# Coverage review: what an established introductory book teaches that this one did not

*Method.* The author learned from Jeff Duntemann's *Assembly Language Step by Step: Programming with Linux* (3rd edition, Wiley, 2009), a 645-page 32-bit NASM book. I compared its **table of contents** with this book's chapters, using `grep` to check whether each topic appears here (Nov 2026). Only topics and chapter structure were compared: no text, examples, or programs were copied, and every addition below was written, built, and run for this book with its own toolchain (`llvm-mc`, `ld`, LLDB). The comparison is a prompt for coverage, not a template.

## Already covered (no change needed)
Number bases and hex arithmetic (Ch. 3); registers, operands, memory addressing, `lea` (Ch. 4, 7); flags, jumps, signed vs unsigned compares (Ch. 5); loops and `make` (Ch. 6, Ch. 24, App. E); the stack, procedures, calling conventions, local labels, macros, include files and libraries (Ch. 9, 10, 24); strings and tables (Ch. 7, 8); linking and `global`/`extern` (Ch. 24); an instruction reference and an ASCII chart (App. B, F); debugger use (Ch. 2 on).

## Gaps found, and where they are now filled
| Topic in the other book | Status here |
|---|---|
| What is inside the box: buses, memory, architecture vs microarchitecture, kernel, multitasking, privilege, hardware vs software interrupts | **Added** to Ch. 1 ("A little closer: what the arrows are") |
| Reading assembler errors and warnings; errors vs bugs | **Added** to Ch. 2 ("When the assembler complains"), with the `llvm-mc` leniency traps found while testing |
| Standard input/output/error, I/O redirection, pipes | **Added** to Ch. 2 (shell basics) |
| Files are bytes; binary vs text; looking at a file with a hex dumper; endianness of file contents | **Added** to Ch. 3 ("A file is just bytes") |
| `mul`, one-operand `imul`, `neg`, `cqo`/`idiv`, `adc`/`sbb`, `movsx` (wide results, multi-register arithmetic) | **Added** to Ch. 4, program `wide.asm` (self-checking) |
| Shifts, rotates (`rol`/`ror`/`rcl`/`rcr`), `bt`/`bts`/`btr`, carry-flag instructions, nibble splitting, multiply by shift-and-add | **Added** to Ch. 5, program `shifts.asm` (self-checking); rows added to App. B |
| Designing with pseudocode and successive refinement | **Added** to Ch. 6 ("Plan before you code") |
| The string instructions (`stos`, `movs`, `lods`, `scas`, `cmps`, `rep`/`repe`/`repne`), the direction flag, overlapping copies | **Added** to Ch. 8, program `blocks.asm`; rows added to App. B |
| Console control with escape sequences (colour, cursor movement); testing whether output is a terminal | **Added** to Ch. 8, program `ansi.asm` (`ioctl` `TCGETS`) |
| Command-line arguments, environment, the initial process stack | **Added** to Ch. 10, program `args.asm` |
| `loop`, `jrcxz`, `xlat` | **Added** to App. B (tested); `loop` is shown with the reason `dec`/`jnz` is preferred |
| BCD/ASCII-adjust instructions (`aaa` ...) | **Deliberately not taught**: they do not exist in 64-bit mode; App. B says so and shows the error |
| Separate chapters on the text editor (Kate), the Insight GUI debugger | **Not applicable**: this book uses a terminal editor of the reader's choice and LLDB/GDB |
| Real-mode segmented memory models; 16-bit registers; what protected mode forbids | **Planned** for Ch. 27 (outline updated) |
| The C library from assembly: `puts`, `printf`, `scanf`, `fgets`, `time`/`localtime`/`strftime`, `rand`/`srand`, `fopen`/`fprintf`, `main(argc, argv)`, calling through a register, reading AT&T output | **Planned** for Ch. 25 (outline updated) |
| Reading and writing files | **Planned** for Ch. 21 (system calls `open`, `read`, `write`, `close`, partial reads and writes; already in the outline) |

## Common data structures (added after the first review)
| Topic | Status here |
|---|---|
| Stack, queue (ring buffer), dynamic array, linked list | Ch. 15 |
| Array of structures vs structure of arrays, hot/cold splitting, cache lines, SIMD over a column | **Added** Ch. 16 (data-oriented design); the project's party is stored as columns; the full rewrite is the end-of-project challenge (`example-dod/`) |
| Hash table: hash function, probing, load factor, growth, deletion, set vs map | **Added** Ch. 17; used for find-by-name in the finished program |
| Binary search tree, binary heap, priority queue, heapsort | **Added** Ch. 18 (nodes in arrays, links are indices) |
| Arena, pool, free list, generational handles | **Added** Ch. 19 |
| Quicksort, merge sort, counting and radix sort, argsort, `lower_bound`/`upper_bound`, bitset | **Added** Ch. 20 |
| Self-balancing trees (AVL, red-black, B-tree), tries, skip lists, graphs, a general-purpose allocator with size classes | **Described, not implemented** (Ch. 18 names AVL and B-trees; Ch. 19 mentions size classes as the challenge); a reader who wants them has the structure of the existing chapters as a pattern |

## Not changed: where this book deliberately differs
64-bit only (no 16-bit segment arithmetic until Ch. 27); `syscall` rather than `int 0x80`; LLVM tools and LLDB rather than NASM, GCC's `gas`, and Insight; a running project (the OSE character manager) rather than stand-alone utilities.
