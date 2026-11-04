# Appendix E — Debugger and Tools Cheat Sheet

Commands for **GDB** and **LLDB**, and for the build and inspection tools used in this book. [Chapters 2, 6, 9, 17, 19, and 20]

**How it was checked.** I ran every command in these tables, in batch mode, against a small assembly program (a few instructions, a call, a data label, and a system call), with GDB 17.1, LLDB 21.1.8, NASM 3.01, GNU binutils 2.46, GCC 15.2, and Clang 21.1.8. Where a command misbehaves for assembly programs, the table says so.

> **Look it up.** [GDB manual](https://sourceware.org/gdb/current/onlinedocs/gdb.html) (inside GDB: `help COMMAND`); [LLDB documentation](https://lldb.llvm.org/) and its [GDB-to-LLDB command map](https://lldb.llvm.org/use/map.html) (inside LLDB: `help COMMAND`); [GNU Binutils](https://sourceware.org/binutils/docs/binutils/) and the [`ld` manual](https://sourceware.org/binutils/docs/ld/); [NASM command-line options](https://www.nasm.us/doc/nasm02.html); the [GNU Make manual](https://www.gnu.org/software/make/manual/); [GCC x86 options](https://gcc.gnu.org/onlinedocs/gcc/x86-Options.html).

## E.1 GDB

Assemble with `-g -F dwarf` (the book's Makefiles do) so GDB knows your labels and source lines.

### Starting

| Command | Does |
|---|---|
| `gdb -q ./prog` | start GDB on a program (`-q` hides the banner) |
| `gdb -q --args ./prog a b` | with command-line arguments (`--args` must come **after** GDB's own options; check with `show args`) |
| `gdb -q -batch -ex 'CMD' -ex 'CMD' ./prog` | run commands without interaction: handy for scripts and for tests |
| `starti` | run and stop at the **very first instruction** |
| `run` (`r`), `run < file` | run (with standard input from a file) |
| `continue` (`c`) | resume |
| `kill`, `quit` (`q`) | stop the program, leave GDB |

### Breakpoints

| Command | Does |
|---|---|
| `break LABEL` (`b`) | stop at a label: `break _start` stops at the first instruction |
| `break LABEL if $rax == 5` | stop only when a condition holds |
| `tbreak LABEL` | a **temporary** breakpoint: removed after it is hit |
| `info breakpoints` | list them, with numbers and hit state |
| `disable N` / `enable N` / `delete N` | switch off, on, or remove breakpoint `N` |
| `ignore N COUNT` | skip the next `COUNT` hits of breakpoint `N` |
| `watch *(int*)&val` | stop when memory **changes** (needs a type: `watch val` is rejected for assembly labels). It does **not** see changes made by the kernel inside a system call (Chapter 10) |

### Stepping

| Command | Does |
|---|---|
| `stepi` (`si`), `stepi N` | execute one instruction (or `N`); steps **into** calls |
| `nexti` (`ni`) | execute one instruction, stepping **over** a `call` |
| `until` / `next` / `step` | advance by source line (one line of your `.asm` file) |
| `finish` | run until the current function returns, then stop in the caller |
| `display/i $pc` | show the next instruction automatically after each stop (`info display` lists them) |

### Looking at registers and values

| Command | Does |
|---|---|
| `info registers` | all general-purpose registers |
| `info registers rax rbx rip` | only the named ones; `info registers eflags` shows `[ CF ZF IF ]` |
| `p $rax`, `p/x $rax` | print a register (decimal; hex) |
| `p/t $rbx`, `p/d $rax`, `p/o 8`, `p/c 72`, `p/a $pc` | binary; signed decimal; octal; character (`72 'H'`); address with symbol |
| `p $eax`, `p $ax`, `p $al` | the 32-, 16-, and 8-bit parts |
| `p $pc`, `p $sp` | the instruction pointer and the stack pointer |
| `set $rax = 100` | change a register |
| `p *(int*)&val`, `p/x *(unsigned int*)&val` | read a variable of a given type at a label's address |
| `set var *(int*)&val = 7`, `set {int}&val = 9` | change memory |
| `p/x (long)&val` | the address of a label |

### Examining memory: `x/NFU address`

`N` = how many; `F` = format; `U` = unit size. Formats: `x` hex, `d` signed decimal, `u` unsigned, `o` octal, `t` binary, `c` character, `s` string, `i` instruction, `a` address. Units: `b` byte, `h` 2 bytes, `w` 4 bytes, `g` 8 bytes.

| Command | Shows |
|---|---|
| `x/4xb &val` | 4 bytes in hex: `0x78 0x56 0x34 0x12` for `0x12345678` (little-endian) |
| `x/dw &val` | one 4-byte value in decimal: `305419896` |
| `x/gx &val` or `x/gx $rsp` | one 8-byte value in hex |
| `x/2wx $rsp` | two 4-byte values at the top of the stack |
| `x/6cb &msg` | 6 characters: `72 'H' 101 'e' ...` |
| `x/s &msg` | a string (it keeps reading until a zero byte, so it can run past a string that has none: Chapter 8) |
| `x/i $pc`, `x/3i double_it`, `x/2i $pc` | disassemble that many instructions |
| `disassemble double_it` | the whole function |
| `info symbol double_it`, `info line double_it` | which section/symbol; which source line and address range |
| `find &val, +200, "Bo"` | search memory for a value (Chapter 12) |

### Stack and flavor

| Command | Does |
|---|---|
| `bt` | backtrace: the chain of active calls (`#0 double_it ()  #1 _start ()`) |
| `info frame` | the current frame: saved `rip`, where registers are saved |
| `set disassembly-flavor intel` | Intel syntax (the default is **AT&T**: `add %rax,%rax`) |
| `~/.gdbinit` containing `set disassembly-flavor intel` | makes it permanent (tested with a temporary `HOME`) |

Not tested in this appendix: GDB's text user interface (`layout regs`, `layout asm`), which needs an interactive terminal; see [TUI](https://sourceware.org/gdb/current/onlinedocs/gdb.html/TUI.html) in the manual.

### A typical session

```console
$ gdb -q ./hello
(gdb) set disassembly-flavor intel
(gdb) break _start
(gdb) run
(gdb) display/i $pc
(gdb) stepi
(gdb) info registers rax rdi
(gdb) x/s &message
(gdb) continue
```

## E.2 LLDB

LLDB is the debugger of the LLVM project (it is the default on macOS). Its commands are longer and more regular; the short forms below are real aliases.

| GDB | LLDB | Notes |
|---|---|---|
| `starti` | `process launch --stop-at-entry` (or `-s`) | see the **warning** below |
| `break _start` + `run` | `breakpoint set -n _start` + `run` | **warning**: LLDB stops *after* the first instruction |
| `break *0x401005` | `breakpoint set --address 0x401005` | |
| `info breakpoints` | `breakpoint list` | |
| `continue` | `continue` (`c`) | |
| `stepi` | `thread step-inst` (`si`) | |
| `nexti` | `thread step-inst-over` (`ni`) or `thread step-over` | |
| `finish` | `thread step-out` | |
| `info registers rax rbx` | `register read rax rbx` | `register read` alone shows the general-purpose set |
| `p/x $rax` | `p/x $rax` (prints `(unsigned long) 0x...`) | `expression -f x -- $rax` also works |
| `x/4xb &val` | `x/4xb &val` or `memory read --size 1 --format x --count 4 &val` | the GDB-style `x/NFU` form works |
| `x/s &msg` | `x/s &msg` | |
| `disassemble double_it` | `disassemble --name double_it` | |
| `x/3i $pc` | `disassemble --count 3 --pc` | |
| `bt` | `bt` | |
| `set disassembly-flavor intel` | `settings set target.x86-disassembly-flavor intel` | `~/.lldbinit` makes it permanent (tested) |
| `gdb -batch -ex ...` | `lldb -b -o '...' -o '...' ./prog` | batch mode |

> **Two LLDB surprises when debugging assembly (both tested).**
> 1. `breakpoint set -n _start` stops at `_start + 5`, **after** the first instruction, because LLDB tries to skip a function's "prologue". Here that hides the instruction you wanted to see.
> 2. A breakpoint placed *exactly at the program's entry address* (`breakpoint set -K false -n _start`, or `--address 0x401000`) is **not hit** by `run`: the program printed its output and exited. To stop on the first instruction use **`process launch --stop-at-entry`**. (In GDB, `break _start` followed by `run` does stop at `_start + 0`.)

## E.3 Building: `make`, `nasm`, `ld`

### A Makefile in one page

```make
all: hello                          # the default target: what "make" builds

hello: hello.o                      # target: prerequisites
	# (recipe lines start with a TAB, not spaces)
	ld -o hello hello.o

hello.o: hello.asm
	nasm -f elf64 -g -F dwarf -o hello.o hello.asm

clean:
	rm -f hello hello.o

.PHONY: all clean                   # these names are not files
```

| Feature | Meaning |
|---|---|
| `target: prerequisites` + a TAB-indented recipe | rebuild `target` if any prerequisite is newer |
| `$@`, `$<`, `$^` | the target; the first prerequisite; all prerequisites |
| `%: %.o` | a **pattern rule**: any program from the `.o` with the same name |
| `PROGS := a b c`, `$(PROGS)` | a variable |
| `make`, `make clean`, `make hello` | build the default / a named target |
| `make -n` | **dry run**: print the commands without running them (tested) |
| `make -B` | rebuild everything, ignoring timestamps |

The book's Makefiles use exactly these features (see `chapters/04-registers-memory-instructions/Makefile` for a pattern rule).

### NASM and the linker

| Command | Does |
|---|---|
| `nasm -f elf64 -g -F dwarf -o x.o x.asm` | assemble to a 64-bit Linux object file, with debug information |
| `nasm -I dir/ ...` | where `%include` looks for files |
| `nasm ... -l x.lst` | also write a **listing**: source lines beside the address and machine code (Chapter 20) |
| `ld -o x x.o` | link an object file into an executable |
| `ld -o x x.o -Map=x.map` | also write a **linker map**: where every section and symbol was placed (Chapter 20) |

A listing line looks like `12 0000000A 4801D8  add rax, rbx`: line number, offset, machine code, source. The map shows, for example, `.text 0x0000000000401000 0x44` and `_start` at `0x401000`.

## E.4 Looking inside programs

Tested on the practice program:

| Command | Shows |
|---|---|
| `objdump -d -M intel prog` | disassembly in Intel syntax (`-M intel`); without it, AT&T |
| `objdump -s -j .data prog` | a hex dump of a section, with ASCII on the right |
| `objdump -h prog` | the sections: name, size, address |
| `objdump -t prog` | the symbol table: address, type, section, name |
| `readelf -h prog` | the ELF header: type `EXEC`, machine, **entry point** |
| `readelf -S -W prog` | the section headers |
| `readelf -s prog` | symbols |
| `nm -n prog` | symbols sorted by address (`T` = code, `D`/`d` = data, lowercase = local) |
| `size prog` | bytes of code, data, and `.bss` |
| `file prog` | what kind of file (`ELF 64-bit LSB executable, x86-64, ... statically linked`) |
| `od -c`, `xxd`, `hexdump -C` | the raw bytes of any output or file (`./prog \| od -c`) |
| `strings prog` | the printable text inside a file |

(Output differs a little between tools and versions. In particular, on a newer Ubuntu `od` may be the Rust re-implementation; `man od` shows which you have.)

## E.5 What the compiler produced

Ask a C compiler for assembly (`-S`), in Intel syntax (`-masm=intel`), at two optimization levels (`-O0` = none, `-O2` = optimized). For the C function `int add(int a, int b) { return a + b; }`, the instruction lines of the output (directives filtered out) are:

```text
gcc -O0 -S -masm=intel          clang -O0 -S -masm=intel        gcc -O2 / clang -O2
------------------------        ------------------------        ---------------------
add:                            add:                            add:
  endbr64                         push rbp                        endbr64   (gcc only)
  push rbp                        mov  rbp, rsp                   lea eax, [rdi+rsi]
  mov  rbp, rsp                   mov  dword ptr [rbp-4], edi     ret
  mov  DWORD PTR -4[rbp], edi     mov  dword ptr [rbp-8], esi
  mov  DWORD PTR -8[rbp], esi     mov  eax, dword ptr [rbp-4]
  mov  edx, DWORD PTR -4[rbp]     add  eax, dword ptr [rbp-8]
  mov  eax, DWORD PTR -8[rbp]     pop  rbp
  add  eax, edx                   ret
  pop  rbp
  ret
```

Read it with Appendix C: the arguments arrive in `edi` and `esi` (the 1st and 2nd arguments), the result leaves in `eax`, and the optimized version is `lea` used as an addition (`lea eax, [rdi+rsi]`, Appendix B). The unoptimized code stores the arguments in memory and reloads them. GCC also emits `endbr64`, an instruction related to a security feature, which you can ignore.

| Command | Does |
|---|---|
| `gcc -S -masm=intel -O0 file.c` | write `file.s` (assembly) |
| `gcc -S -masm=intel -O2 file.c` | the same, optimized |
| `clang -S -masm=intel -O2 file.c` | the same with Clang (both accept `-masm=intel`) |
| `gcc -c -O2 file.c` then `objdump -d -M intel file.o` | the machine code the compiler actually made: `8d 04 37  lea eax,[rdi+rsi*1]` |

Compiler output depends on the compiler version and flags (Chapter 20).
