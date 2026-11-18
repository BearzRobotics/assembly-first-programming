# Chapter 24 — Object Files, Linking, and Executables

**Prerequisites:** Chapters 2 (assemble and link a program), 9 (functions and the calling convention), and 12 (records). Chapter 10 pasted shared code into programs with `.include` and promised that this chapter would do it properly.

**By the end of this chapter you can:**
- Explain what an **object file** contains: sections, a symbol table, and relocations.
- Split a program into several files with `.globl` and `.extern`, and link them.
- Read the output of `nm`, `objdump`, and `readelf` and say what each line means.
- Explain **relocations**: what the assembler leaves blank and what the linker fills in.
- Explain, at last, why this book writes variables as `[rip + name]`.
- Describe the layout of an **ELF** executable, and how the kernel turns it into a running process.
- Compare **static** and **dynamic** linking, using real numbers.
- Diagnose the common linker errors: `undefined reference`, `multiple definition`, and a missing entry point.
- Rebuild the OSE character manager from separate object files (milestone).

## 24.1 Why two steps?

Since Chapter 2 every program was built in two steps: `llvm-mc` turns a `.asm` file into a `.o` file, and `ld` turns the `.o` file into an executable. With one source file the split looks like ceremony. It stops looking that way as soon as a program has more than one file:

- **Big programs are written in pieces.** Each file can be assembled and understood on its own.
- **Pieces are reused.** The input/output helpers from Chapters 9 and 10 are needed by every program in the project.
- **Rebuilds are faster.** Change one file, and only that file is assembled again (§24.9).

The price is that one file will use things *defined in another file*. The assembler cannot know where those will end up, so it leaves a blank and a note, and the **linker** fills in the blank once it has seen every piece. Most of this chapter is about those notes.

The names for the pieces: an **object file** is the assembler's output for one source file: machine code, but not yet a program. A **linker** combines object files into an **executable**.

## 24.2 A program in two files

Files: [`main.asm`](main.asm) and [`greet.asm`](greet.asm). The second *offers* a function and a counter; the first *uses* them.

```gas
# greet.asm: OFFERS a function and a counter          # main.asm: USES them
.globl print_greeting                                 .extern print_greeting     # "defined elsewhere"
.globl greeting_count                                 .extern greeting_count
.data                                                 .globl _start
greeting: .ascii "Hello from another file!\n"
.equ greeting_len, . - greeting                       .text
greeting_count: .long 0                               _start:
.text                                                     call  print_greeting
print_greeting:                                           call  print_greeting
    ...  (write the greeting)                             mov   edi, [rip + greeting_count]
    inc   dword ptr [rip + greeting_count]                mov   eax, 60
    ret                                                   syscall
```

(The real files are in the directory; the above is the shape.) Two new directives do all the work:

- **`.globl name`** *exports* a name: other files may use it. Without it, a label is **local** to its own file.
- **`.extern name`** says "this name is *not* defined in this file; the linker will find it".

> **Look it up.** [`.globl`](https://sourceware.org/binutils/docs/as/Global.html) in the GNU assembler manual. `llvm-mc` treats any name that is used but not defined as imported, so `.extern` documents your intent rather than changing the result.

<!-- expect: make -s clean; env -u MAKEFLAGS make 2>&1 => ld -o greeter main.o greet.o -->
<!-- expect: make -s clean; env -u MAKEFLAGS make 2>&1 => llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o greet.o greet.asm -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; ./greeter | wc -l => 2 -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; ./greeter >/dev/null; echo $? => 2 -->
```console
$ make
llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o main.o main.asm
llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o greet.o greet.asm
ld -o greeter main.o greet.o
$ ./greeter; echo $?
Hello from another file!
Hello from another file!
2
```

Each `.asm` file was assembled **without ever seeing the other**. Yet `main.asm` called a function it has no code for, and read a variable it does not contain. The rest of this section shows how, with the tools that let you look inside.

```text
   main.asm  --llvm-mc-->  main.o  --+
                                  +--  ld  -->  greeter  (one executable)
   greet.asm --llvm-mc-->  greet.o --+
```

> **Cheat sheet.** Appendix E §E.4 has every inspection command below, with its useful flags. (`make show` in this directory runs all of them on this program.)

## 24.3 Symbols

A **symbol** is a name with an address (or with the note "address unknown"). Every label (except the private `.L` ones), every `.globl`, and every `.extern` becomes an entry in the object file's **symbol table**. The tool `nm` lists it:

<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; LC_ALL=C nm main.o => 0000000000000000 T _start -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; LC_ALL=C nm main.o =>                  U greeting_count -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; LC_ALL=C nm greet.o => 0000000000000019 D greeting_count -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; LC_ALL=C nm greet.o => 0000000000000019 a greeting_len -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; LC_ALL=C nm greet.o => 0000000000000000 d greeting -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; LC_ALL=C nm greet.o => 0000000000000000 T print_greeting -->
```console
$ nm main.o
0000000000000000 T _start
                 U greeting_count
                 U print_greeting

$ nm greet.o
0000000000000000 d greeting
0000000000000019 D greeting_count
0000000000000019 a greeting_len
0000000000000000 T print_greeting
```

The letter says what kind of symbol it is. The manual page says: "If lowercase, the symbol is usually local; if uppercase, the symbol is global (external)."

| Letter | Meaning | In the output above |
|---|---|---|
| `T` / `t` | defined in the code section (`.text`); global / local | `_start` and `print_greeting` are exported; a local label would be `t` |
| `D` / `d` | defined in initialized data (`.data`) | `greeting_count` is exported (`D`); `greeting` is private (`d`) |
| `B` / `b` | defined in `.bss` | `rng_state` in §24.9 |
| `U` | **undefined**: used here, defined elsewhere | `print_greeting` and `greeting_count` in `main.o` |
| `A` / `a` | an absolute value, not an address | `greeting_len`, created by `.equ` |

Read `main.o`: "I define `_start`. I need `greeting_count` and `print_greeting` from someone." Read `greet.o`: "I define `print_greeting` and `greeting_count` for everybody; `greeting` is my private business." The linker's job, in one sentence, is to match every `U` with a `T` or `D`.

(The book's local labels, such as `.Lrng_seed_store`, begin with `.L`. The assembler treats that prefix as "private to this file" and leaves such labels out of the symbol table, so they never appear in `nm`.)

> **Look it up.** `man nm`, and [GNU Binutils: nm](https://sourceware.org/binutils/docs/binutils/nm.html).

## 24.4 Relocations: the blanks the assembler leaves

Look at the machine code of `main.o`. `objdump -dr` shows the code **and** the notes for the linker, called **relocations**:

<!-- run: make -s clean; make -s greeter >/dev/null 2>&1; objdump -dr -M intel main.o | sed -n '/<_start>:/,$p' -->
```console
$ objdump -dr -M intel main.o
0000000000000000 <_start>:
   0:	e8 00 00 00 00       	call   5 <_start+0x5>
			1: R_X86_64_PLT32	print_greeting-0x4
   5:	e8 00 00 00 00       	call   a <_start+0xa>
			6: R_X86_64_PLT32	print_greeting-0x4
   a:	8b 3d 00 00 00 00    	mov    edi,DWORD PTR [rip+0x0]        # 10 <_start+0x10>
			c: R_X86_64_PC32	greeting_count-0x4
  10:	b8 3c 00 00 00       	mov    eax,0x3c
  15:	0f 05                	syscall
```

The `call` instruction is `e8` followed by four bytes: the distance to the target. The assembler has written **zeros**, because it has no idea where `print_greeting` is. Below each blank is a relocation: *"at byte 1, put the distance to `print_greeting`, adjusted by −4"*. After linking:

<!-- run: make -s clean; make -s greeter >/dev/null 2>&1; objdump -d -M intel greeter | sed -n '/401000:/,/40100a:/p' -->
```console
$ objdump -d -M intel greeter
  401000:	e8 13 00 00 00       	call   401018 <print_greeting>
  401005:	e8 0e 00 00 00       	call   401018 <print_greeting>
  40100a:	8b 3d 09 10 00 00    	mov    edi,DWORD PTR [rip+0x1009]        # 402019 <greeting_count>
```

The blanks are filled in. The same table can be listed on its own with `readelf -r main.o` (its `.rela.text` part lists the three relocations above; with `-g` it also lists relocations for the debug sections).

### The arithmetic

A relocation of type `R_X86_64_PC32` (and `R_X86_64_PLT32`, which for a function inside the same executable gives the same number) stores a 32-bit number computed as

> **S + A − P**: the symbol's final address (**S**), plus an addend (**A**), minus the address of the 4 bytes being patched (**P**).

The ABI defines the symbols: S is "the value of the symbol", A "the addend used to compute the value", and P "the place (section offset or address) of the storage unit being relocated". For the first call: **S** = `0x401018` (where the linker put `print_greeting`), **A** = −4 (the assembler's note, because a relative jump counts from the *end* of the 4 bytes, and rip already points past the instruction), **P** = `0x401001` (the first call's 4 blank bytes sit at offset 1 of `_start` at `0x401000`).

```text
   in main.o:    e8 00 00 00 00      relocation: R_X86_64_PLT32, offset 1, print_greeting, addend -4

   the linker learns:     S = 0x401020      P = 0x401001      A = -4
                          S + A - P  =  0x401018 - 4 - 0x401001  =  0x13

   in greeter:   e8 13 00 00 00      call 0x401018 <print_greeting>
```

`0x13` is exactly what the linked file contains. (The second call, 5 bytes later, has `0x0e`: the same target, a smaller distance. The data load works the same way: `0x401010 + 0x1009 = 0x402019`, the address of `greeting_count`.)

### The common relocation types

| Type | Patches | Value | Used for |
|---|---|---|---|
| `R_X86_64_PC32` | 4 bytes | S + A − P | a distance from the instruction: `call`, `jmp`, `[rip+...]` data access |
| `R_X86_64_PLT32` | 4 bytes | L + A − P | a `call` through a *procedure linkage table* entry (dynamic linking, §24.8) |
| `R_X86_64_64` | 8 bytes | S + A | a full 64-bit absolute address, e.g. `.quad message` |
| `R_X86_64_32S` | 4 bytes | S + A | a 32-bit absolute address (sign-extended), e.g. `mov rsi, offset message` |

(The values and the definitions of S, A, P, and L come from the System V x86-64 ABI's table of relocation types. In this chapter's listings `llvm-mc` used `R_X86_64_PLT32` for the `call`s and `R_X86_64_PC32` for the `[rip + ...]` data access; NASM would write `PC32` for both.)

> **Look it up.** [System V AMD64 psABI](https://gitlab.com/x86-psabi/x86-64-abi), the chapter on relocations (section numbers vary by edition); the ELF specification, [Tool Interface Standard ELF](https://refspecs.linuxfoundation.org/elf/gabi4+/contents.html); `man 5 elf`; and `objdump` ([manual](https://sourceware.org/binutils/docs/binutils/objdump.html), `-d` disassemble, `-r` show relocations) and `readelf` ([manual](https://sourceware.org/binutils/docs/binutils/readelf.html), `-r` relocations).

## 24.5 `[rip + x]`, finally explained

Since Chapter 4, every variable in this book has been written `[rip + name]`, and I promised an explanation. Here is the experiment, [`rel_yes.asm`](rel_yes.asm) against [`rel_no.asm`](rel_no.asm): the **same load** of a variable from `.data`, written `mov eax, [rip + x]` and `mov eax, [x]`. Run `make rel`:

<!-- run: make -s clean; make -s rel 2>&1 -->
```console
--- rel_yes.o ([rip + x])
   0:	8b 05 00 00 00 00    	mov    eax,DWORD PTR [rip+0x0]        # 6 <f+0x6>
			2: R_X86_64_PC32	.data-0x4
--- rel_no.o (absolute address)
   0:	8b 04 25 00 00 00 00 	mov    eax,DWORD PTR ds:0x0
			3: R_X86_64_32S	.data
```

| | `[rip + x]` | `[x]` |
|---|---|---|
| how the variable is found | `[rip + distance]`: **relative** to the instruction | `ds:0x...`: an **absolute** address, written into the code |
| relocation | `R_X86_64_PC32` (S + A − P) | `R_X86_64_32S` (S + A) |
| instruction length | 6 bytes | 7 bytes |
| NASM equivalent | `default rel`, then `[x]` | NASM's old default (NASM 3 warns: `implicit DEFAULT ABS is deprecated`) |

Why it matters: an instruction that says "the variable is 0x1009 bytes after me" is correct **wherever the program is loaded**. An instruction with an absolute address is correct only if the program is loaded exactly where the linker assumed. Code that works wherever it is loaded is called **position-independent**. Our own static executables are loaded at a fixed address, so absolute addresses would work for them. But the dynamic programs of §24.8 are position-independent on purpose. I ran a small one three times outside the debugger:

```text
main is at 0x613447d18149 ...
main is at 0x624fdb07f149 ...
main is at 0x60412bfce149 ...
```

The address differs on every run: the operating system loads the program somewhere new each time (address space layout randomization; `cat /proc/sys/kernel/randomize_va_space` prints 2 on this machine). Only the low 12 bits stay the same, `0x149`. Under a debugger the address is fixed, because debuggers switch randomization off by default. Our static program's entry point is always `0x401000`.

So writing `[rip + x]` makes your assembly *behave like compiler output*, ready to link with position-independent C code in Chapter 25.

## 24.6 What the linker does

Linking is a handful of steps:

1. **Collect** the pieces: the `.text` of each object file together, the `.data` together, and so on.
2. **Assign addresses**: decide where each piece goes. On this system the code starts at `0x401000` and the data at `0x402000` (a first page at `0x400000` holds the file's own headers).
3. **Resolve symbols**: match every `U` (undefined) with a definition elsewhere.
4. **Apply relocations**: fill in the blanks (§24.4) now that every address is known.
5. **Write the ELF file**, and record the **entry point**: the address where the kernel will start running.

The linker is *not* creative: it does not compile or change your instructions, only place them and patch the relocations. The order of object files on the command line does not matter here: `ld -o prog greet.o main.o` gives the same working program (tested).

**The entry point.** By default `ld` starts the program at the symbol **`_start`**; that is why we write `.globl _start` in every program. You can name it differently with `-e`:

<!-- expect: make -s entry >/dev/null 2>&1; ./entry; echo $? => 7 -->
```console
$ ld -e begin -o entry entry.o      # entry.asm defines 'begin' instead of _start
$ ./entry; echo $?
7
```

> **Look it up.** [GNU ld manual: Options](https://sourceware.org/binutils/docs/ld/Options.html) (`-e`, `-o`, `-m`) and [Setting the Entry Point](https://sourceware.org/binutils/docs/ld/Entry-Point.html).

### What goes wrong: three linker messages

All three were reproduced. Learn to recognize them.

**1. `undefined reference`: a name was used but never exported.** Remove `.globl print_greeting` from `greet.asm`:

<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; ld -o /tmp/x24 main.o 2>&1 => main.asm:11:(.text+0x1): undefined reference to `print_greeting' -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; ld -o /tmp/x24 main.o 2>&1 => main.asm:12:(.text+0x6): undefined reference to `print_greeting' -->
```text
ld: main.o: in function `_start':
main.asm:11:(.text+0x1): undefined reference to `print_greeting'
main.asm:12:(.text+0x6): undefined reference to `print_greeting'
```

One line per *use*, with the source line (because we assemble with `-g`). Both files assembled fine: each is correct on its own. Check `nm greet.o`: the name is now lowercase `t`, local. The two usual causes are a missing `.globl`, and a misspelled name (`print_greting` is a different symbol).

**2. `multiple definition`: two files define the same global name.**

```text
ld: dup.o: in function `_start':
dup.asm:5: multiple definition of `_start'; main.o:main.asm:11: first defined here
```

**3. `cannot find entry symbol _start`: only a warning.**

<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; ld -o /tmp/x24 greet.o 2>&1 => warning: cannot find entry symbol _start; defaulting to 0000000000401000 -->
```text
ld: warning: cannot find entry symbol _start; defaulting to 0000000000401000
```

This one is dangerous. The link *succeeds*, and the program begins at the start of `.text`, whatever happens to be there. That is the broken program of §24.10.

## 24.7 The ELF executable

`ld` writes an **ELF** file (Executable and Linkable Format). Everything you have built since Chapter 2 is one. `readelf` shows its structure. First the **header**, for the two-file program:

<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; readelf -h greeter => Entry point address:               0x401000 -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; readelf -h greeter => Start of section headers:          9264 (bytes into file) -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; readelf -h greeter => Number of section headers:         10 -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; readelf -h greeter => Number of program headers:         3 -->
<!-- expect: make -s clean; make -s greeter >/dev/null 2>&1; readelf -h greeter => Machine:                           Advanced Micro Devices X86-64 -->
```console
$ readelf -h greeter
  Magic:   7f 45 4c 46 02 01 01 00 ...
  Class:                             ELF64
  Data:                              2's complement, little endian
  Type:                              EXEC (Executable file)
  Machine:                           Advanced Micro Devices X86-64
  Entry point address:               0x401000
  Start of program headers:          64 (bytes into file)
  Start of section headers:          9264 (bytes into file)
  Number of program headers:         3
  Number of section headers:         10
```

(The `Start of section headers` number depends on how long the path of the directory is that you build in, because `-g` records that path in the debug information: yours may differ from this one, which was measured in this repository's checkout. Every other line is the same everywhere.)

The first four bytes are the magic number `7f 45 4c 46`: `7f` and the letters `ELF`. The header says it is 64-bit, little-endian, for x86-64, and where the entry point is.

An ELF file has **two tables**, for two different readers:

| | **Sections** | **Segments** (program headers) |
|---|---|---|
| For | the **linker** (and debuggers) | the **kernel's loader** |
| Describes | the *logical pieces*: `.text`, `.data`, `.symtab` ... | *what to copy into memory*, and with which permissions |
| Command | `readelf -S` | `readelf -l` |

<!-- run: make -s clean; make -s greeter >/dev/null 2>&1; readelf -S -W greeter | sed -n '4,13p' -->
```console
$ readelf -S -W greeter
  [Nr] Name              Type            Address          Off    Size   ES Flg Lk Inf Al
  [ 0]                   NULL            0000000000000000 000000 000000 00      0   0  0
  [ 1] .text             PROGBITS        0000000000401000 001000 000037 00  AX  0   0  4
  [ 2] .data             PROGBITS        0000000000402000 002000 00001d 00  WA  0   0  1
  [ 3] .debug_aranges    PROGBITS        0000000000000000 00201d 000060 00      0   0  1
  [ 4] .debug_info       PROGBITS        0000000000000000 00207d 000154 00      0   0  1
  [ 5] .debug_abbrev     PROGBITS        0000000000000000 0021d1 000042 00      0   0  1
  [ 6] .debug_line       PROGBITS        0000000000000000 002213 000085 00      0   0  1
  [ 7] .symtab           SYMTAB          0000000000000000 002298 0000f0 18      8   4  8
  [ 8] .strtab           STRTAB          0000000000000000 002388 00004c 00      0   0  1
```

`.text` is code (flags `A`lloc, e`X`ecute); `.data` is writable (`W`) data. The four `.debug_*` sections exist because the Makefile assembles with `-g`: they map addresses back to source lines for the debugger. `.symtab` and `.strtab` hold the symbols `nm` showed. Sections with address 0 are for tools and **are not loaded** when the program runs. (A `.bss` section appears only if the program has uninitialized data.)

<!-- run: make -s clean; make -s greeter >/dev/null 2>&1; readelf -l -W greeter | sed -n '/Program Headers/,/^$/p' -->
```console
$ readelf -l -W greeter
Program Headers:
  Type           Offset   VirtAddr           PhysAddr           FileSiz  MemSiz   Flg Align
  LOAD           0x000000 0x0000000000400000 0x0000000000400000 0x0000e8 0x0000e8 R   0x1000
  LOAD           0x001000 0x0000000000401000 0x0000000000401000 0x000037 0x000037 R E 0x1000
  LOAD           0x002000 0x0000000000402000 0x0000000000402000 0x00001d 0x00001d RW  0x1000
```

<!-- expect: cd ../../projects/ose-character-manager/ch24-linked && make -s >/dev/null 2>&1; readelf -l -W character | grep RW | awk '{print $5, $6}' | sed 's/0x0*/0x/g' => 0x382 -->
<!-- expect: cd ../../projects/ose-character-manager/ch24-linked && make -s >/dev/null 2>&1; readelf -l -W character | grep RW | awk '{print $5, $6}' | sed 's/0x0*/0x/g' => 0x3a0 -->
Three `LOAD` segments: read-only (the headers), read and execute (the code), read and write (the data). Never writable *and* executable: that is a safety property you get from the layout. For a program with a `.bss` the third segment has `MemSiz` larger than `FileSiz`: for the character manager it is `0x382` bytes in the file and `0x3a0` in memory, and the difference is the zero-filled `.bss`, which costs no file space.

```text
   the FILE  greeter  (9888 bytes)                         the PROCESS (after the kernel loads it)

   0x0000  +----------------------+                         0x400000  +----------------+  r--
           | ELF header (64 B)    |   segment 1 ------------>         | headers        |
           | program headers      |   (offset 0, 0xe8 B)              +----------------+
           |  3 x 56 B            |
   0x1000  +----------------------+                         0x401000  +----------------+  r-x
           | .text  (0x37 bytes)  |   segment 2 ------------>         | your code      |
   0x2000  +----------------------+                         0x402000  +----------------+  rw-
           | .data  (0x1d bytes)  |   segment 3 ------------>         | your data      |
   0x201d  +----------------------+                                   +----------------+
           | .debug_* (4 of them) |   NOT loaded: for the debugger    (then, far away:)
   0x2288  +----------------------+                         0x7ffff...  [vdso], [stack]
           | .symtab .strtab      |   NOT loaded: for tools
           | .shstrtab            |
   0x2420  +----------------------+
           | section headers      |   NOT loaded: for the linker and debuggers
           | (10 x 64 B)          |
   0x26a0  +----------------------+  end of file
```

The **kernel** does the rest. When you run `./greeter`, `execve` (Chapter 1) reads the program headers and maps each `LOAD` segment into a new address space at its `VirtAddr` with its permissions, sets up a stack, and jumps to the entry point. You can see the result in a live process: in LLDB, `process launch --stop-at-entry` and then `memory region 0x400000`, `memory region 0x401000`, and `memory region 0x402000` show exactly three file-backed ranges, with the permissions `r--`, `r-x`, and `rw-` and the names `PT_LOAD[0]`, `PT_LOAD[1]`, and `PT_LOAD[2]` (the program-header entries they came from). In GDB, `starti` then `info proc mappings` lists the same three (as `r--p`, `r-xp`, `rw-p`), plus the kernel's `[vdso]` and the `[stack]`.

**Why is a file with 55 bytes of code 9,888 bytes long?** Look at the offsets: the segments start at multiples of `0x1000` (a memory page), so the file is mostly padding between them (and the debug and symbol tables). Each segment must begin on a page boundary, because permissions are set a page at a time. `strip` removes the symbol tables (`strip prog` took one test program from 9,000 to 8,504 bytes, `nm` then says `no symbols`, and the program still runs): the symbols were never needed for running, only for tools.

> **Look it up.** `man 5 elf` ([elf(5)](https://man7.org/linux/man-pages/man5/elf.5.html)) describes the header, section headers, and program headers field by field; and `man strip` ([strip](https://sourceware.org/binutils/docs/binutils/strip.html)).

## 24.8 Static and dynamic linking

Everything so far was **static** linking: `ld` combined all the code the program needs into one file. A program like `hello` needs no library, because it talks to the kernel directly. Most programs use the C library (Chapter 25), and there are two ways to include it:

- **Static:** copy the library's code into your executable.
- **Dynamic:** leave it out. The executable lists the library by name, and a program called the **dynamic loader** finds the library and links it **when the program starts**.

To see the difference with real numbers, I compiled the same small C program (it calls `printf` and `strlen`; Chapter 25 explains C) both ways, and compared it with the two-file assembly program:

| | file size | sections | type (`file`) |
|---|---|---|---|
| our assembly `greeter` | 9,096 bytes | 6 | statically linked |
| C program, **dynamic** (the default) | 16,000 bytes | 31 | dynamically linked, `pie executable` |
| C program, **static** (`gcc -static`) | 816,880 bytes | 28 | statically linked |

(Sizes depend on your compiler and C library version.) The static C program is **51 times bigger**, because it contains the part of the C library it uses. The dynamic one stays small because the library is *shared*: every dynamic program on the machine uses the same copy of `libc.so.6` in memory.

What makes a dynamic program dynamic is visible:

```console
$ readelf -d greet_dyn | grep NEEDED
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]

$ readelf -l -W greet_dyn | grep -E 'INTERP|interpreter'
  INTERP    0x000374 ...
      [Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]

$ ldd greet_dyn
	linux-vdso.so.1 (0x...)
	libc.so.6 => /usr/lib/x86_64-linux-gnu/libc.so.6 (0x...)
	/lib64/ld-linux-x86-64.so.2 (0x...)
```

- `NEEDED` lists the libraries the program requires.
- The **`INTERP` segment** names the dynamic loader, `/lib64/ld-linux-x86-64.so.2`. The kernel starts *that* program first, and it loads the libraries and then jumps to your entry point.
- `ldd` lists what the loader would load. On a static program it says `not a dynamic executable`, which is true of all the assembly programs of this book.
- A dynamic executable has extra sections for the machinery: `.interp`, `.dynamic`, `.dynsym`, `.dynstr`, `.plt`, `.got`, and more (a static one has none).

You can watch the loader work. Under `strace` (Chapter 2 §2.8), the *static* program only exits, while the *dynamic* one first opens the library cache and the C library, before `main` runs:

```console
$ strace -e trace=execve,openat ./greet_dyn
execve("./greet_dyn", ["./greet_dyn"], ...) = 0
openat(AT_FDCWD, "/etc/ld.so.cache", O_RDONLY|O_CLOEXEC) = 3
openat(AT_FDCWD, "/usr/lib/x86_64-linux-gnu/libc.so.6", O_RDONLY|O_CLOEXEC) = 3
```

The loader can narrate itself, too: `LD_DEBUG=libs ./greet_dyn` prints lines such as `find library=libc.so.6 [0]; searching` and `trying file=/usr/lib/x86_64-linux-gnu/libc.so.6` (see `man ld.so`).

**How does a call to a library function get resolved?** The executable calls a small stub in the **PLT** (procedure linkage table), and that stub jumps to an address stored in the **GOT** (global offset table). The loader fills in the GOT with the real address of `printf`, by default when the function is first called. The manual for the loader says so: the environment variable `LD_BIND_NOW` "causes the dynamic linker to resolve all symbols at program startup instead of deferring function call resolution to the point when they are first referenced" (`man ld.so`). That stub call is the `R_X86_64_PLT32` relocation of §24.4: "call the PLT entry for this name".

| | Static | Dynamic |
|---|---|---|
| File size | big | small |
| Needs libraries installed at run time | no | **yes** (the `NEEDED` ones) |
| Start-up work | none | the loader finds and maps libraries |
| Fixing a library bug | rebuild every program | update the one library |
| Memory when many programs run | each has its own copy | one shared copy |

> **Look it up.** `man ld.so` ([ld.so(8)](https://man7.org/linux/man-pages/man8/ld.so.8.html): the loader, `LD_DEBUG`, library search), `man ldd`, and `readelf -d` ([manual](https://sourceware.org/binutils/docs/binutils/readelf.html)).

## 24.9 OSE milestone: the character manager, linked

Directory: [`projects/ose-character-manager/ch24-linked/`](../../projects/ose-character-manager/ch24-linked/)

Chapters 10 to 12 used `.include "io.inc"` to paste the helper code into the program. That worked, but it re-assembled the helpers every time and mixed two jobs: sharing **code** and sharing **declarations**. We now separate them, the way C does with `.c` and `.h` files:

| | Textual (Chapters 10–12) | Linked (this chapter) |
|---|---|---|
| The helper **code** | `.include "io_functions.inc"` pastes it in | `io.asm` is assembled on its own into `io.o` and **linked** |
| Names used across files | all visible, pasted together | declared with `.extern` (users) and `.globl` (providers) |
| The **record layout** and **macros** | `.include` | `.include "character.inc"` and `"macros.inc"` (still textual: they generate no code of their own) |

Two small restructurings made this possible without copying code. The library has **one** copy of each function, in `io_functions.inc` and `random_functions.inc`. The old `io.inc` and `random.inc` are now thin wrappers that include them, so Chapters 10–12 behave as before; the new `io.asm` and `random.asm` are wrappers that add `.globl` lines and include the same code. I checked that the restructuring changed nothing: the Chapter 12 program built against the old files and against the new ones has **byte-identical `.text` and `.data`** (only the symbol table differs, by 32 bytes, because it records the new file names).

`character.asm` now declares what it borrows:

```gas
.include "macros.inc"               # text macros (defstr, say)
.include "character.inc"            # the record layout: like a C header file

.extern write_buf
.extern write_z
.extern write_p
.extern write_num
.extern read_line
.extern parse_uint
.extern rng_seed_system
.extern rng_seed
.extern roll_dice
```

and the Makefile links three object files:

```make
character: character.o io.o random.o
	ld -o character character.o io.o random.o
```

Look at the symbol tables, which tell the story:

```console
$ nm -u character.o          # what character.o BORROWS
parse_uint read_line rng_seed rng_seed_system roll_dice write_buf write_num write_p write_z

$ nm io.o | grep ' T '       # what io.o OFFERS
parse_uint read_line strlen write_buf write_num write_num_pad write_p write_z
```

`character.o` borrows exactly the nine names it declared; `io.o` offers eight, two of which (`strlen` and `write_num_pad`) this program never uses (that is fine: `strlen` is used inside `io.o` itself). And look at `random.o`:

```console
$ nm random.o | grep ' [Tb] '
0000000000000097 T rng_next32
000000000000003e T rng_seed
0000000000000000 T rng_seed_system
0000000000000000 b rng_state
00000000000000d6 T rng_uniform
000000000000010a T roll_dice
```

`rng_state`, the generator's 64-bit state, is a lowercase **`b`**: it lives in `.bss` and is **not exported**. Only the functions in `random.asm` can touch it, so no other file can accidentally reset it to zero (the bug of Chapter 11). Hiding names that others do not need is one of the real benefits of separate files.

The 37 calls to `write_buf` in `character.o` are 37 relocations (`readelf -r character.o`); the linker patched every one.

### The tests do not change

The point of a refactor is that nothing visible changes. The same 12 test scripts, with the same expected outputs as in Chapters 10 to 12, pass against the linked program, and the dice sanity script gives the same `1800 scores, mean 10.493`:

```console
$ make test
pass  tests/edit-name-length.in
...                                  (12 tests)
pass  tests/unknown-choices.in
--- dice sanity check
1800 scores, mean 10.493 (expected 10.5)
```

### `make` now rebuilds only what changed

This is the practical reward. I changed one file at a time and ran `make`:

```text
first build:                      llvm-mc character.asm, io.asm, random.asm; ld
touch lib/random_functions.inc:   llvm-mc random.asm; ld            (character.o, io.o untouched)
touch lib/macros.inc:             llvm-mc character.asm; ld          (io.o, random.o untouched)
touch nothing:                    make: 'character' is up to date.
```

For a program of three files this saves little. For a program of three hundred files it is the difference between a one-second rebuild and a ten-minute one.

## 24.10 Guided exercises

1. **Predict, then check.** Without running anything, write down what `nm main.o` and `nm greet.o` will show if you add `.globl greeting_len` to `greet.asm` (a constant made with `.equ`). Then run them.
2. **A third file.** Write `util.asm` that exports a function `shout` printing `HEY!`, and call it from `main.asm`. Link all three objects. Which two files need changes, and what does each need?
3. **Break it on purpose.** Remove `.globl greeting_count` from `greet.asm`. Predict the linker message, then check it with `nm greet.o`: what letter does the symbol have now, and why?
4. **A custom entry point.** Rename `_start` to `begin` in a one-file program and link it with `ld -e begin`. Check the result with `readelf -h`.
5. **Strip it.** Run `strip` on a copy of `greeter`. How much smaller is the file, what does `nm` say, and does it still run?
6. **Count it.** Write a four-line C program, build it with and without `-static`, and compare file sizes, number of sections (`readelf -h`), and the output of `ldd`.

## 24.11 Independent challenge

Write two files that **call each other**: `ping.asm` defines `ping(n) = n + pong(n-1)` (with `ping(0) = 0`), and `pong.asm` defines `pong(n) = n + ping(n-1)`. Each needs the *other's* name, so each file has an `.extern` for a name defined in the other. A small `_start` calls `ping(4)` and exits with the result (4 + 3 + 2 + 1 = 10). Which `nm` letters appear in each object file? Why can the linker handle this when a single-pass tool could not?

## 24.12 Broken programs

Two, in `debugging/broken/`. Diagnose each with the tools of this chapter and write down the root cause.

- [`24-forgot-global/`](../../debugging/broken/24-forgot-global/): the program will not link. What does the message mean, and which `nm` command confirms the cause?
- [`24-misspelled-start/`](../../debugging/broken/24-misspelled-start/): the build "succeeds", the program prints `Hello!` and then crashes. Find where the program *actually* starts (`readelf -h`, `nm`) and explain why it crashes at address `0x1`. Hint: reread the third linker message in §24.6, and Chapter 9's unbalanced stack.

## 24.13 Documentation exercise

1. In `man 5 elf`, find the field of the ELF header that holds the entry point, and the meaning of the `p_flags` bits in a program header. Match them to `readelf -l`'s `R`, `E`, and `W`.
2. In the System V x86-64 ABI, find the relocation table. For `R_X86_64_32S`, what is the formula, and what does "sign-extended" imply about where the program may be loaded?
3. In the GNU `ld` manual, find what `-e` does and what the default entry point is. Where is the "defaulting to" warning of §24.6 explained?

## 24.14 Summary

- Assembling and linking are separate jobs. The assembler produces an **object file**: code, a **symbol table**, and **relocations**. The linker combines object files, assigns addresses, matches every undefined symbol with a definition, and applies the relocations.
- `.globl` exports a name; `.extern` imports one. `nm` shows the result: `U` undefined, `T`/`D` global, lowercase local.
- A **relocation** is a note: "patch these bytes with the address of this symbol". The relative kind (`S + A − P`) is what `call` and `[rip + ...]` use.
- `[rip + x]` makes data accesses relative to `rip`: position-independent, with a relative relocation instead of an absolute one.
- An **ELF** file has **sections** (for the linker) and **segments** (for the kernel's loader). The loader maps the `LOAD` segments with their permissions and jumps to the entry point; `.symtab` is for tools and is never loaded.
- **Static** linking copies library code into the file; **dynamic** linking leaves it out, lists it as `NEEDED`, and lets a loader find it at start-up. For one small program: 16,000 bytes dynamic against 816,880 static.
- Linker errors are about **names**: `undefined reference` (not exported or misspelled), `multiple definition`, and the dangerous warning `cannot find entry symbol`.
- Separate files let `make` rebuild only what changed, and let a file keep names private.

## 24.15 Transfer: other languages

Everything in this chapter is about the **linker**, and the linker does not care which language wrote an object file. Instead of just saying so, I built the same tiny function in C, Rust, and Zig; called all three from assembly; and linked the four object files with the plain `ld` you have used all chapter. The sources are in [`languages/`](languages/) (`make` there runs it). Tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, and Python 3.14.4.

### Four languages, one linker

The same function, `add(a, b)`, in three languages:

```c
/* c_add.c */
int c_add(int a, int b) { return a + b; }
```

```rust
// rust_add.rs
#![no_std]
#[unsafe(no_mangle)]
pub extern "C" fn rust_add(a: i32, b: i32) -> i32 { a.wrapping_add(b) }
#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! { loop {} }
```

```zig
// zig_add.zig
export fn zig_add(a: i32, b: i32) i32 {
    return a +% b; // +% is wrapping addition
}
```

(The Rust lines about `no_std` and `panic_handler` only say "no standard library needed" so that the object file has no run-time dependencies.)

**A note on Rust editions.** The spelling `#[unsafe(no_mangle)]` and `unsafe extern "C" { ... }` is required by Rust's 2024 edition (the default of new `cargo` projects). I tested the older spelling, `#[no_mangle]` and plain `extern "C" { ... }`: it compiles in the 2015 and 2021 editions but is **rejected in 2024** (`error: unsafe attribute used without unsafe`, `error: extern blocks must be unsafe`). The new spelling compiled in all four editions I tried (2015, 2018, 2021, 2024) with rustc 1.99.1, so the examples use it. The attribute is documented in the [Rust Reference](https://doc.rust-lang.org/reference/abi.html) (`no_mangle`) and [external blocks](https://doc.rust-lang.org/reference/items/external-blocks.html). Each compiler writes an **ELF object file**, and `nm` shows that each one exports its function exactly as `global` would:

```console
$ make nm
--- c_add.o
0000000000000000 T c_add
--- rust_add.o
0000000000000000 T rust_add
--- zig_add.o
0000000000000000 T zig_add
```

(The Rust object also exports a mangled name for its panic handler; see below.) [`main.asm`](languages/main.asm) calls the three functions, each with `edi = 20, esi = 22`, and adds the results:

```console
$ make && ./mixed; echo $?
126
```

126 = 3 × 42. Assembly, C, Rust, and Zig code is now one program. The reason is the two things you met in Chapters 9 and 24: every one of these compilers writes the **same object-file format** (ELF), and the functions use the **same calling convention** (System V: arguments in `edi` and `esi`, the result in `eax`). To the linker, `T c_add` is `T c_add`, whoever wrote it.

How each language spells the three roles that `.globl`, `.extern`, and "no `.globl`" played in assembly:

| | export (like `.globl`) | import (like `.extern`) | keep it private |
|---|---|---|---|
| **Assembly** | `.globl f` | `.extern f` | a label without `.globl` |
| **C** | a plain function | declare it: `int f(int);` | `static` (`nm`: lowercase `t`) |
| **Rust** | `#[unsafe(no_mangle)] pub extern "C" fn f` | `unsafe extern "C" { fn f(x: i32) -> i32; }` | a private `fn` (`nm`: lowercase `t`) |
| **Zig** | `export fn f` | `extern fn f(x: i32) i32;` | a plain `fn` (not in the symbol table at all) |

All four cells in the "private" column and the Rust and Zig imports were built and checked with `nm`.

### Both directions

Zig and Rust can also *call* a function you wrote in assembly, using their own `extern`. [`asm_double.asm`](languages/asm_double.asm) is `int asm_double(int x)` (just `lea eax, [rdi+rdi]` and `ret`):

```zig
// zig_quad.zig
extern fn asm_double(x: i32) i32;
export fn zig_quad(x: i32) i32 { return asm_double(asm_double(x)); }
```

```rust
// rust_quad.rs  (a call through "extern" is `unsafe`: the compiler cannot check assembly)
unsafe extern "C" { fn asm_double(x: i32) -> i32; }
#[unsafe(no_mangle)]
pub extern "C" fn rust_quad(x: i32) -> i32 { unsafe { asm_double(asm_double(x)) } }
```

```console
$ make twoway && ./twoway; echo $?     # main2.asm calls zig_quad(5) + rust_quad(5) = 20 + 20
40
$ nm zig_quad.o | grep asm_double
                 U asm_double
```

`U asm_double`: the very same "undefined, borrowed" entry that `.extern` made in `main.o` in §24.3.

### Name mangling: when the language renames your function

C leaves names alone. Languages with namespaces, modules, and overloading must put that information *into* the symbol name, which is called **mangling**. Rust's default is visible if you leave out `#[unsafe(no_mangle)]`:

```console
$ make mangle                      # rustc -C opt-level=0, no #[no_mangle]
0000000000000000 T rust_mangled::plain_add
```

`nm -C` ("demangle") shows the readable name; the real symbol is `_RNvCseSuSmsZpyyu_12rust_mangled9plain_add`, which includes a hash specific to the crate (the two crates in these examples got different ones), and which nobody would want to type. That is why `#[unsafe(no_mangle)]` is needed to export a function for others to link to. (At `opt-level=2` the optimizer drops the unused function from the object file altogether: a function nobody calls and that cannot be named from outside is not kept.)

### C: the same errors you already know

```console
$ make cstatic                     # two.c: one `static` function, one plain
0000000000000000 t helper
0000000000000012 T visible
$ make cerror                      # use.c calls missing(), which nobody defines
use.c:(.text+0xe): undefined reference to `missing'
collect2: error: ld returned 1 exit status
```

`static` gives a lowercase `t`, like a label without `.globl`, and a call to a function nobody defined gives the same `undefined reference` you reproduced in assembly in §24.6. (The C compiler hands the real work to `ld`: `collect2` is a wrapper that reports its failure.)

Zig can also act as a C compiler and linker: `zig cc` compiled and linked a C program here. It uses its own linker, `ld.lld`, so the same mistake reads a little differently, though the idea is identical:

```text
ld.lld: error: undefined symbol: missing
>>> referenced by use.c:2
```

### Python: there is no link step

A Python program is never linked, so it has no linker errors. Names are looked up **while the program runs**, when the line that uses them is reached:

```console
$ python3 pyuse.py                 # print(...) then: import module_that_does_not_exist
this line runs first
Traceback (most recent call last):
  ...
```

The first line was printed, and only then did the missing module stop the program. Likewise a function that calls an undefined name can be *defined* without complaint, and fails with `NameError: name 'missing_function' is not defined` only when called. The mistakes the linker catches before the program ever starts (`undefined reference`) are caught by an interpreter only when execution reaches them. (`import` works much like the dynamic loader of §24.8: it finds the library when it is needed, at run time.)

### Dynamic linking problems show up at start-up

A program linked to a shared library cannot even start if the library is gone. `make so` builds a small shared library and a program that needs it, runs it, then moves the library away:

```console
$ readelf -d useso | grep NEEDED
 0x0000000000000001 (NEEDED)             Shared library: [libgreetlib.so]
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
$ ./useso
hello from a shared library
$ mv libgreetlib.so libgreetlib.so.moved
$ ./useso
./useso: error while loading shared libraries: libgreetlib.so: cannot open shared object file: No such file or directory
```

That is the dynamic loader of §24.8 failing before `main` ever runs. It is one common way for a program that works on one machine to fail on another: the other machine has different libraries, or none.

**OSE milestone:** the character manager is built from separate object files (`character.o`, `io.o`, `random.o`), with the same tests passing unchanged.
