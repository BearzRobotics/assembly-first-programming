# Appendix E — Debugger and Tools Cheat Sheet

Commands for **GDB** and **LLDB**, and for the build and inspection tools used in this book. [Chapters 2, 6, 9, 10, 11, 22, 24, and 20]

**How it was checked.** I ran every command in these tables, in batch mode, against a small assembly program (a few instructions, a call, a data label, and a system call), with GDB 17.1, LLDB 21.1.8, LLVM 21.1.8 (`llvm-mc`, `llvm-objdump`), GNU binutils 2.46, GCC 15.2, and Clang 21.1.8. Where a command misbehaves for assembly programs, the table says so.

> **Look it up.** [GDB manual](https://sourceware.org/gdb/current/onlinedocs/gdb.html) (inside GDB: `help COMMAND`); [LLDB documentation](https://lldb.llvm.org/) and its [GDB-to-LLDB command map](https://lldb.llvm.org/use/map.html) (inside LLDB: `help COMMAND`); [GNU Binutils](https://sourceware.org/binutils/docs/binutils/) and the [`ld` manual](https://sourceware.org/binutils/docs/ld/); [NASM command-line options](https://www.nasm.us/doc/nasm02.html); the [GNU Make manual](https://www.gnu.org/software/make/manual/); [GCC x86 options](https://gcc.gnu.org/onlinedocs/gcc/x86-Options.html).

> **Which debugger?** The book teaches **LLDB** (Chapter 2 §2.8) and shows GDB commands in later chapters' transcripts. §E.2 lists LLDB; §E.1 lists GDB; every command below exists in both, and the two sections use the same order so you can read them side by side.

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

> **A third surprise: `.include` and line numbers (tested).** `llvm-mc -g` writes one file name into the debug information. Code that arrives through `.include` (Chapters 10 to 15) is therefore reported under the *including* file's name with the included file's own line numbers, so `breakpoint set -f number.asm -l 35` stops inside the included `write_z`. Break on a label instead (`breakpoint set -n after_parse`, GDB: `break after_parse`), or on an address (`breakpoint set -a 0x401021`). Programs linked from separate files (Chapter 24) are not affected.

> **Two more LLDB surprises (both tested).** (4) In batch mode, `lldb -b -o run -o bt ...` **skips every command after a signal stop** (SIGSEGV, SIGFPE, SIGTRAP): nothing after the stop is run or printed. Put the commands in a file and use `lldb -b -s FILE ./prog`, which does run them (breakpoint and watchpoint stops are not affected). (5) For an address in a gap between mappings, `memory region` is usually right (`---`: the case in Chapter 14's `after_free`), but in one test (`debugging/broken/14-stale-pointer`) it reported `rwx` for a page that GDB's `info proc mappings` and the kernel's SIGSEGV message both show as unmapped. Cross-check with the fault message or `/proc/PID/maps`.

## E.3 Building: `make`, `llvm-mc`, `ld`

### A Makefile in one page

```make
all: hello                          # the default target: what "make" builds

hello: hello.o                      # target: prerequisites
	# (recipe lines start with a TAB, not spaces)
	ld -o hello hello.o

hello.o: hello.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o hello.o hello.asm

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

### The assembler and the linker

| Command | Does |
|---|---|
| `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o x.o x.asm` | assemble to a 64-bit Linux object file, with debug information |
| `llvm-mc -I dir/ ...` | where `.include` looks for files |
| `llvm-mc --defsym N=5 ...` | define the assembler constant `N` from the command line (for `.if` / `.ifndef`) |
| `llvm-mc -triple=x86_64-linux-gnu --show-encoding --output-asm-variant=1 x.asm` | print each instruction with its machine-code bytes in a comment (a **listing**, Chapter 25) |
| `llvm-objdump -d -l --x86-asm-syntax=intel x.o` | disassemble with the source line above each instruction (needs `-g`) |
| `ld -o x x.o` | link an object file into an executable |
| `ld -e begin -o x x.o` | link with an entry point other than `_start` (here `begin`; Chapter 24) |
| `ld -o x x.o -Map=x.map` | also write a **linker map**: where every section and symbol was placed (Chapter 25) |

A `--show-encoding` line looks like `add rax, rbx   # encoding: [0x48,0x01,0xd8]`: the instruction, then its bytes. The map shows, for example, `.text 0x0000000000401000 0x44` and `_start` at `0x401000`.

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
| `objdump -dr -M intel file.o` | disassembly **with relocations**: each blank the linker must fill, such as `R_X86_64_PC32 print_greeting-0x4` (Chapter 24) |
| `readelf -r file.o` | the relocation table (`.rela.text` for the code) |
| `readelf -l -W prog` | the program headers (**segments**): what the kernel loads, and with which permissions |
| `readelf -d prog` | the dynamic section: the `NEEDED` shared libraries of a dynamic program |
| `nm -u file.o` | only the **undefined** symbols: what the file borrows from others |
| `ldd prog` | the shared libraries a dynamic program needs; `not a dynamic executable` for a static one |
| `strip prog` | remove the symbol tables (the program still runs; `nm` then says `no symbols`) |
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

Compiler output depends on the compiler version and flags (Chapter 25). Chapter 25 §25.10 compares the listings of a loop at `-O0` and `-O2` in gcc and clang, and shows AT&T syntax next to Intel. For a *listing* (bytes per source line) use `llvm-mc --show-encoding -output-asm-variant=1`; for a linker *map* use `-Wl,-Map=file.map` (§25.11).

## E.6 Tracing: `strace`, `ltrace`, and GDB's `catch syscall`

Three tools answer three different questions about a running program. [Chapters 2, 10, 11, 21, 22, and 20]

| Question | Tool |
|---|---|
| What did my program ask the **kernel** to do? | `strace` (system calls) |
| What **library functions** did it call? | `ltrace` (works on dynamically linked programs only) |
| Why did *this instruction* behave this way? | GDB (§E.1) |

> **Look it up.** `man 1 strace` ([strace project](https://strace.io/)), `man 1 ltrace`; GDB manual, *Catchpoints*.

Tested with strace 6.19, ltrace 0.7.91, and GDB 17.1.

### strace

| Command | Does |
|---|---|
| `strace ./prog` | print every system call, its arguments, and its result (to **standard error**) |
| `strace -o out.txt ./prog` | write the trace to a file, so it does not mix with the program's own output |
| `strace -e trace=read ./prog` | show only some calls; `-e trace=read,write` for several; `-e trace=!write` for all *except* `write` |
| `strace -c ./prog` | do not list the calls; print a **summary table** (calls, errors, time per call) |
| `strace -s 200 ./prog` | show up to 200 bytes of each string (the default is 32, after which strace prints `...`) |
| `printf 'q\n' \| strace -e trace=read ./prog` | trace a program that reads standard input |

A trace line is `name(arguments) = result`. Examples from this book's programs:

```text
write(1, "Hello, world!\n", 14)         = 14                          the hello program
exit(0)                                 = ?                          exit never returns: "?"
read(0, "q", 1)                         = 1                          the menu reads ONE byte per call
getrandom("\x62\xb4\xe9\x5e\x4b\x32\x1d\xca", 8, 0) = 8          the seed (bytes differ each run)
open("/no/such/file", O_RDONLY)         = -1 ENOENT (No such file or directory)
read(99, 0x7fff1f4e54b0, 1)             = -1 EBADF (Bad file descriptor)
[ Process PID=113816 runs in 32 bit mode. ]                          a program that uses int 0x80
```

Things to know:

- **Errors are decoded.** The raw kernel result is `-errno` in `rax` (`-2` for `ENOENT`; Appendix D §D.4); `strace` shows the C-style `-1 ENOENT (message)`.
- **Your own programs make only the calls you wrote**; the `hello` program above makes three (`execve`, `write`, `exit`). A six-line C program that calls `printf` made 35 calls (memory setup, loading libraries, and so on) before and around its one `write`.
- **A summary of a whole session:** `printf '1\n2\n3\nabc\nq\n' | strace -c ./character` printed, for example, 52 `write` calls, 14 `read` calls, and 1 each of `execve` and `getrandom`.
- **Files:** `strace -e trace=openat,read,write,close,rename,fsync ./prog` is the view for Chapter 21's programs. Each file the program opens appears once as `openat(AT_FDCWD, "path", flags, mode) = FD`, and every later call on that `FD` is that file: you can count the reads, see how many bytes each returned (the number after the `=`; compare with the count it asked for, the last argument), and see the `fsync` and `rename` of a safe save. On a pipe the same program shows reads that return fewer bytes than were asked for.
- **Mode message:** `[ Process PID=... runs in 32 bit mode. ]` means the program is a 32-bit program, or (a classic bug) a 64-bit program that is calling the kernel with `int 0x80` (Appendix C §C.8).

### ltrace

`ltrace ./prog` prints the **library** calls of a dynamically linked program, with arguments and results. It cannot trace this book's assembly programs, which are linked statically with no libraries:

```console
$ ltrace ./hello
Couldn't find .dynsym or .dynstr in "/proc/.../exe"
```

It is for Chapter 25, where C and assembly call each other. For a small C program that calls `strlen` and `printf`:

```console
$ ltrace ./greet
strlen("Brannoc")                                = 7
printf("Hello, %s! (%zu letters)\n", "Brannoc", 7) = 28
Hello, Brannoc! (7 letters)
+++ exited (status 0) +++
```

Compare with `strace ./greet`, which shows the 35 system calls underneath, including the single `write(1, "Hello, Brannoc! (7 letters)\n", 28)` that `printf` finally made.

### GDB: stop at system calls

| Command | Does |
|---|---|
| `catch syscall write` | stop when the program makes a `write` call (and again when it returns) |
| `catch syscall 1` | the same, by number (`write` is 1) |
| `catch syscall` | stop at **every** system call |
| `p $orig_rax` | the number of the call you are stopped at (`1` for `write`); the arguments are still in `rdi`, `rsi`, `rdx`, ... |
| `info breakpoints` | lists catchpoints, with `delete N` to remove them |

For `hello`, `catch syscall write` then `run` stops with `Catchpoint 1 (call to syscall write)`, `p $orig_rax` prints `1`, and `p/d $rdx` prints `14`; `continue` stops again with `(returned from syscall write)`.

## E.7 Finding answers with `grep`, binutils, and the coreutils

Much of assembly programming is *looking things up* and *looking inside files*. A few small tools, combined with `|` (the pipe, which feeds one command's output to the next), answer most questions. Every command below was run on Ubuntu 26.04.

### Searching text: `grep`

| Command | What it does |
|---|---|
| `grep -n syscall hello.asm` | lines containing `syscall`, with line numbers |
| `grep -i 'enoent' file` | ignore upper/lower case |
| `grep -w write file` | match the whole word only (not `rewrite`) |
| `grep -r '__NR_write' /usr/include` | search every file under a directory |
| `grep -rl ENOENT /usr/include/asm-generic` | print only the *names* of matching files |
| `grep -A3 -B1 'RETURN VALUE' file` | show 3 lines after and 1 before each match |
| `grep -v '^;' file` | invert: lines that do **not** start with `;` |
| `grep -c . file` | count the matching (non-empty) lines |
| `grep -E 'syscall\|ret' file` | extended regular expressions: `\|` here means *or* (type a plain `|` in the shell) |

### Searching documentation

- **Manual pages**: `man 2 write` for the system call (section 2), `man 3 printf` for C library functions, `man 7 ascii` for overviews. Search inside a page by typing `/word` and Enter; `n` for the next match. From a script: `man 2 write | grep -A3 'RETURN VALUE'`.
- **Which page?** `man -k keyword` (same as `apropos`) searches the one-line descriptions: `man -k 'file descriptor'`. `apropos -s 2 write` limits it to system calls.
- **System call numbers**: `grep -n '__NR_write ' /usr/include/x86_64-linux-gnu/asm/unistd_64.h` prints `#define __NR_write 1`. The file has 388 lines on our machine. Error numbers: `grep -n ENOENT /usr/include/asm-generic/errno-base.h` prints `#define ENOENT 2`.
- **GNU tool manuals**: `info as`, `info ld`, or `ld --help | grep -i entry`. Tool options: `objdump --help | grep disas`.

### Looking inside programs with binutils (and `grep`)

| Command | What it answers |
|---|---|
| `objdump -d -M intel hello` | the machine code as Intel-syntax instructions |
| `objdump -d -M intel hello \| grep syscall` | where are the `syscall` instructions? (two, at `401019` and `401025` in our `hello`) |
| `nm hello \| grep -i start` | where is `_start`? (the `T` line: `401000`, in the code section; the `D` line is `__bss_start`, the linker's marker) |
| `readelf -S hello` | the sections (`.text`, `.data`, ...) and where they load |
| `strings -n 5 hello` | printable text inside a file (finds your `Hello, world!`) |
| `objdump -s -j .data hello` | hex dump of just the data section |
| `file hello` | what kind of file is this? |

**LLVM's `llvm-objdump`** takes the same arguments and can colour its output, which makes registers and numbers easy to tell apart: `llvm-objdump -d --x86-asm-syntax=intel --no-show-raw-insn --disassembler-color=on hello`. Add `| less -R` to page through coloured output. LLVM has matching tools for the rest of binutils: `llvm-nm`, `llvm-readelf`, `llvm-objcopy`.

### The rest of the coreutils

| Command | Use |
|---|---|
| `wc -l file` | count lines (`wc -c` bytes) |
| `head -n 20` / `tail -n 20` | the first or last lines of a file or a pipe |
| `sort`, `uniq -c` | order lines; count repeats |
| `cut -d' ' -f1` | pick a column |
| `find . -name '*.asm'` | find files by name |
| `diff a b` / `cmp a b` | compare two files line by line / byte by byte |
| `xxd file` / `od -An -tx1 file` | hex dump |
| `echo $?` | the exit status of the last command (Chapter 2) |

For example, to count the system calls a program makes: `strace -o t.txt ./hello; wc -l t.txt`.
