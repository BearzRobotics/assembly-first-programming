# Chapter 2 — Set Up and Run Your First Program

**Prerequisites:** Chapter 1; a computer that can run x86-64 Linux (Windows users: WSL, set up in §2.1).

**By the end of this chapter you can:**
- Assemble, link, and run a small program using `llvm-mc`, `ld`, and `make`.
- Say what each line of the example does (at first, as "magic words" we revisit later).
- Look inside the finished executable.

## 2.1 Set up your environment

Every program in this book runs on **x86-64 Linux** (the LLVM assembler `llvm-mc`, Intel syntax). If you already use Linux on an Intel or AMD computer, skip to *Install the tools*. If you use Windows, install **WSL**, which runs a real Linux inside Windows.

### Check your processor

The programs are machine code for x86-64 processors (Intel and AMD). In a Linux terminal, run:

```console
$ uname -m
x86_64
```

If it prints `x86_64`, you are set. If it prints `aarch64` or `arm64`, your processor is ARM (Apple Silicon Macs, Raspberry Pi, Windows-on-ARM laptops) and the book's examples **will not run natively**. You then use a virtual machine that emulates an x86-64 PC (see "Other computers" below).

### Windows: install WSL

**WSL** (Windows Subsystem for Linux) is Microsoft's way to run Linux on Windows. You need Windows 10 version 2004 (build 19041) or later, or Windows 11.

1. Open **PowerShell** or **Command Prompt** *as administrator* (right-click it, "Run as administrator").
2. Run:

   ```console
   > wsl --install
   ```

3. **Restart** your computer when asked. After the restart, Ubuntu finishes installing and asks you to create a Linux **username and password**. (The password is for `sudo`; it does not echo as you type.)
4. Open the **Ubuntu** app (or **Windows Terminal**, then the Ubuntu tab). You now have a Linux prompt. Everything below happens *there*, not in PowerShell.

Check that it is WSL 2 (the version this book was tested on): in PowerShell run `wsl -l -v` and look for `2` under `VERSION`. If the install fails or hangs, see Appendix A for troubleshooting. Common causes are virtualization switched off in the BIOS and a stuck download.

**Keep your files inside Linux.** Work in your Linux home directory (for example `~/asm-book`), *not* under `/mnt/c/...` (your Windows drives). Microsoft recommends storing files in the WSL file system for the best speed when you work in Linux tools.

> **Look it up (Microsoft's official documentation).** [Install WSL](https://learn.microsoft.com/en-us/windows/wsl/install), [Basic WSL commands](https://learn.microsoft.com/en-us/windows/wsl/basic-commands), [Set up a WSL development environment](https://learn.microsoft.com/en-us/windows/wsl/setup/environment), [Working across file systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems), [Troubleshooting WSL](https://learn.microsoft.com/en-us/windows/wsl/troubleshooting). Appendix A has the details, and a quick troubleshooting list.

### Other computers: use a virtual machine

If you are not on Windows (WSL) and not on an x86-64 Linux computer, the answer is a **virtual machine** (VM): a simulated computer in which you install Ubuntu Linux and do everything in this book.

| Your computer | Use |
|---|---|
| Linux, x86-64 | Nothing extra: you have it |
| Windows, x86-64 | WSL (above); a VM also works |
| **Mac with an Intel processor** | **VirtualBox** with an x86-64 Ubuntu |
| **Mac with Apple Silicon (M1 and later)** | **UTM**, which *emulates* an x86-64 PC (VirtualBox cannot run x86 systems on Apple Silicon) |
| ARM Windows or ARM Linux computer | The same as Apple Silicon: emulate x86-64, or use another computer |

Whichever you choose, finish by opening a terminal in the new Linux and running `uname -m`: it must print `x86_64`. Appendix A §A.3 has the step-by-step guide, the image to download, and what to expect (emulation is slower than a real PC, but the book's programs are tiny).

> **Look it up (official documentation).** [VirtualBox downloads](https://www.virtualbox.org/wiki/Downloads) and its [user manual](https://www.virtualbox.org/manual/UserManual.html); Ubuntu's tutorial [How to run Ubuntu Desktop on a virtual machine using VirtualBox](https://ubuntu.com/tutorials/how-to-run-ubuntu-desktop-on-a-virtual-machine-using-virtualbox); [UTM](https://mac.getutm.app/) and its [documentation](https://docs.getutm.app/).

### Install the tools

You need `llvm-mc` (the assembler, from the `llvm` package), `ld` (linker, part of `binutils`), `make`, `lldb` (debugger; `gdb` is the alternative), and `objdump`/`readelf` (inspection tools, also in `binutils`). We also install `gcc` now because later chapters use it; `strace`, a tool that shows every system call a program makes (§2.8); and `git`, to download the book's files. On Ubuntu (including WSL):

```console
$ sudo apt update
$ sudo apt install llvm make binutils lldb gdb gcc strace git
```

Then download the book's files (every program in this book is in them):

```console
$ git clone https://github.com/BearzRobotics/assembly-first-programming.git
$ cd assembly-first-programming
```

`sudo` runs a command as the administrator and asks for the password you created. Check that everything is there:

```console
$ llvm-mc --version | head -2
$ ld --version | head -1
$ lldb --version
$ gdb --version | head -1
$ strace -V | head -1
```

Version numbers will differ from ours. This book was tested with LLVM 21.1, GNU binutils 2.46, GDB 17.1, LLDB 21.1, GCC 15.2, strace 6.19, and Make 4.4.1 on Ubuntu 26.04. Older versions mostly work, but exact output (and a few warnings) can differ. From the repository root, `make check-tools` lists any tool that is missing. A few more are optional or are needed only later: `lldb` (a second debugger, Appendix E §E.2), `clang` (Chapter 25: it also assembles `.s` files, and the Windows project uses LLVM) and `ltrace` (Chapter 25), and `qemu-system-x86` (Part V). Appendix A §A.4 has one command that installs everything at once.

> **Look it up.** Each tool documents itself: `man ld`, `llvm-mc --help`, `info make`, `man objdump`. Online: [llvm-mc command guide](https://llvm.org/docs/CommandGuide/llvm-mc.html), [GNU Make manual](https://www.gnu.org/software/make/manual/), [GDB manual](https://sourceware.org/gdb/current/onlinedocs/gdb.html), [GNU Binutils](https://sourceware.org/binutils/docs/binutils/). All of these are collected in [`reference/resources.md`](../../../reference/resources.md).

### An editor

Any text editor works. In the terminal, `nano hello.asm` is the simplest. If you prefer Visual Studio Code on Windows, its WSL extension opens your Linux folders directly (official guide: [Developing in WSL](https://code.visualstudio.com/docs/remote/wsl)).

### The command line in five minutes

Every step in this book happens in a **terminal**, so you need a handful of commands for moving around the file system. If you already use a shell, skip ahead. The `$` is the prompt; you type what follows it.

```text
$ pwd                 # print working directory: where am I?
$ ls                  # list the files here   (ls -l: details; ls -a: include hidden files)
$ mkdir asm           # make a new directory (folder) called asm
$ cd asm              # change directory: go into asm
$ cd ..               # go up one level   (.. = parent; . = here; ~ = your home directory)
$ cd                  # with no argument: go straight home
$ cp a.txt b.txt      # copy a file
$ mv b.txt c.txt      # move or rename a file
$ cat c.txt           # print a file's contents
$ rm c.txt            # remove a file: there is no recycle bin, it is gone
$ rm -r asm           # remove a directory and everything in it (be careful!)
$ rmdir asm           # remove a directory, but only if it is empty
$ man ls              # read the manual page for any command (q quits)
```

**Streams and redirection.** Every program starts with three open **file descriptors**: 0 is **standard input** (the keyboard), 1 is **standard output** (the screen), and 2 is **standard error** (also the screen, but a separate channel for error messages). Your `hello` writes to descriptor 1, which is why the `1` in `mov rdi, 1` means "the screen". The shell can reconnect these channels without the program knowing:

```text
$ ./hello > out.txt        # standard output goes to a file (replacing it); out.txt now holds the 14 bytes
$ ./hello >> out.txt       # ... or appends to the file
$ ./hello | wc -c          # a pipe: this program's output becomes the next program's input; prints 14
$ ls /nonexistent 2> err.txt   # only standard error goes to the file
$ ./prog < input.txt       # standard input comes from a file instead of the keyboard
```

<!-- expect: ./hello | wc -c => 14 -->
<!-- expect: strace ./hello 2>&1 >/dev/null => write(1, "Hello, world!\n", 14)         = 14 -->
<!-- expect: strace ./hello 2>&1 >/dev/null => exit(0)                                 = ? -->
<!-- expect: readelf -h hello => 0x401000 -->

You will use `<` and `|` constantly from Chapter 6 on, to feed a program its input in tests. (Each line above was run; `wc -c` counts bytes.)

Three habits save time. **Tab completes** names: type `cd ass` and press Tab. **The up arrow** recalls the previous command. And a path that starts with `/` is **absolute** (from the root of the file system, for example `/home/you/assembly_book`); anything else is **relative** to where you are now. In WSL, your Windows files are under `/mnt/c/`, but work in your Linux home directory (`~`); it is much faster. Appendix E §E.7 has more commands (`grep`, `find`, and friends) for searching.

## 2.2 The program

File: [`hello.asm`](hello.asm)

<!-- listing: hello.asm:4-22 -->
```gas
.intel_syntax noprefix

.globl _start               # make the label _start visible to the linker

.data
message: .ascii "Hello, world!\n"  # 10 is the newline character
.equ length, . - message            # assembler computes the byte count

.text
_start:
    mov rax, 1              # system call number 1 = write
    mov rdi, 1              # file descriptor 1 = standard output
    mov rsi, offset message # address of the bytes to write
    mov rdx, offset length  # how many bytes
    syscall                 # ask the kernel to do it

    mov rax, 60             # system call number 60 = exit
    mov rdi, 0              # exit status 0 = success
    syscall
```

### Build and run

<!-- run: rm -f hello hello.o; env -u MAKEFLAGS -u MAKELEVEL -u MFLAGS make --no-print-directory 2>&1; echo '$ ./hello'; ./hello -->
```console
$ make
llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o hello.o hello.asm
ld -o hello hello.o
$ ./hello
Hello, world!
```

(Tested on Ubuntu 26.04, x86-64, LLVM and binutils from the distribution packages.)

## 2.3 What just happened

> **Cheat sheet.** Appendix B (instructions and directives) and Appendix D §D.1 and §D.2 (system call numbers and which register holds which argument).

**Two steps.** `llvm-mc` turns `hello.asm` into an **object file** (`hello.o`) containing machine code. Its options say: `-filetype=obj` write an object file (not text); `-triple=x86_64-linux-gnu` the machine and operating system to assemble for (this is how one LLVM can serve many processors); `-g` record the source line numbers for GDB. `ld`, the **linker**, turns the object file into a runnable **executable**. Chapter 24 explains why there are two steps. The `Makefile` just records these two commands so you do not retype them; `make` reruns only what changed.

**Reading the source.** Each line is `label: instruction operands # comment`. Everything after `#` is a comment for humans. (Do not use `;` for comments: in `llvm-mc` a semicolon *separates statements*, so `mov rax, 1 ; mov rdi, 1` is two instructions on one line.)

- `.intel_syntax noprefix` switches the assembler to Intel syntax with plain register names (`rax`, not `%rax`). By default `llvm-mc` reads the older AT&T syntax; Appendix B §B.9 says more.

- `.data` and `.text` split the program into data (things the program reads) and code (instructions). Directives (instructions to the assembler, not the CPU) begin with a dot.
- `.ascii` places the bytes of the text (`\n` is the newline character, byte 10) into memory. `message` is a **label**: a name for the address where they start.
- `.equ length, . - message` makes `length` equal to the number of bytes since `message`. `.` means "here". The assembler computes it; no byte is stored.
- `offset message` means "the address of `message`" as a plain number. **This is the most important `llvm-mc` habit:** in Intel syntax, a bare name as an operand (`mov rsi, message`) means "read the memory at `message`" (and `mov rdx, length` would read memory at address 14 and crash). Whenever you want a name's *value or address* as a number, write `offset name`. Plain numbers (`mov rax, 1`) and registers need nothing.
- `mov rax, 1` copies the number 1 into register `rax`. `mov` is the most common instruction you will use.
- `syscall` hands control to the Linux kernel. The kernel looks in `rax` to see *which* service you want. The remaining registers carry that service's arguments.
- `write` (number 1) needs: a file descriptor (`rdi`; 1 means standard output), an address (`rsi`), and a byte count (`rdx`).
- `exit` (number 60) needs the exit status in `rdi`.

> **Look it up: system calls.**
> - What `write` and `exit` do: `man 2 write`, `man 2 _exit` ([write(2)](https://man7.org/linux/man-pages/man2/write.2.html), [_exit(2)](https://man7.org/linux/man-pages/man2/exit.2.html)).
> - Which register holds which argument: `man 2 syscall`, in the table titled *Architecture calling conventions* ([syscall(2)](https://man7.org/linux/man-pages/man2/syscall.2.html)). For x86-64 it says: number in `rax`, arguments in `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9`.
> - Which number is which call: `grep -w __NR_write /usr/include/x86_64-linux-gnu/asm/unistd_64.h` (prints `1`), or the [kernel's syscall table](https://github.com/torvalds/linux/blob/master/arch/x86/entry/syscalls/syscall_64.tbl).
>
> **Look it up: instructions and directives.**
> - `mov` and `syscall`: [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2, *MOV—Move*, *SYSCALL—Fast System Call*. The *Intel® 64 and IA-32 Architectures Software Developer's Manual* (SDM) is one large PDF; open it and search (Ctrl-F) for the entry title. Volume 2 has one entry per instruction, each with a *Description*, an *Operation* section in pseudocode, and *Flags Affected*. (Intel's [SDM landing page](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html) lists the current edition; section numbers can shift between editions.)
> - `llvm-mc` implements the directives of the GNU assembler, whose manual is the reference: `.ascii`: [Ascii](https://sourceware.org/binutils/docs/as/Ascii.html). `.equ`: [Equ](https://sourceware.org/binutils/docs/as/Equ.html). Sections: [Section](https://sourceware.org/binutils/docs/as/Section.html). `.globl`: [Global](https://sourceware.org/binutils/docs/as/Global.html). Intel syntax: [i386-Syntax](https://sourceware.org/binutils/docs/as/i386_002dSyntax.html). The tool itself: [llvm-mc](https://llvm.org/docs/CommandGuide/llvm-mc.html).

**Boilerplate for now.** `.globl _start` ("global") and the section lines are ceremony you can copy. `_start` is where Linux begins running your program; we explain sections and symbols properly in Chapter 24.

> **Which registers, which numbers?** These come from the Linux system-call ABI, not from the CPU itself. You will learn to look them up yourself in Chapter 23.

### Coming from 32-bit assembly, or from an older tutorial?

Many books and tutorials teach **32-bit** Linux assembly, where a program calls the kernel with `int 0x80`. This book uses **64-bit** Linux and the `syscall` instruction. The two look alike but are different interfaces. Here is the same call both ways:

```text
        64-bit (this book)                     32-bit (older tutorials)
        ------------------                     ------------------------
        mov rax, 1      # write                mov eax, 4      # write
        mov rdi, 1      # stdout               mov ebx, 1      # stdout
        mov rsi, offset message                mov ecx, offset message
        mov rdx, offset length                 mov edx, offset length
        syscall                                int 0x80
```

The system call **numbers differ** (`write` is 1 in the 64-bit table and 4 in the 32-bit table; `exit` is 60 and 1), and so do the **argument registers** (`rdi, rsi, rdx, r10, r8, r9` against `ebx, ecx, edx, esi, edi, ebp`). The optional file [`hello32.asm`](hello32.asm) is the complete 32-bit version of this chapter's program; build it with `make hello32` and run `./hello32`. It needs a Linux kernel with 32-bit support, which most have (the one this book was written on does).

Do not mix the two. `int 0x80` still works inside a 64-bit program, but it uses the **32-bit** table and registers, which is the classic mistake in §2.7. Appendix C §C.8 compares 32-bit and 64-bit in full, including the 32-bit function-call convention and a checklist for porting 32-bit code.

### When the assembler complains (and when it does not)

Everyone mistypes. The assembler reports errors with the file, line, and column, then quotes the line and points at the problem. These are the ones you are most likely to meet; I made each mistake on purpose:

| You wrote | `llvm-mc` says | What it means |
|---|---|---|
| `mvo rax, 1` | `invalid instruction mnemonic 'mvo'` | a misspelled instruction name |
| `mov eax, rbx` | `invalid operand for instruction` | the operands do not fit the instruction: here the sizes differ (32 against 64 bits) |
| `mov [rip + x], 1` | `ambiguous operand size for instruction 'mov'` | nothing says how many bytes to store; write `mov dword ptr [rip + x], 1` |
| `mov byte [rip + x], 1` | `Expected 'PTR' or 'ptr' token!` | in this assembler the size keyword needs `ptr` (NASM does not) |
| `mov rax, 1 ; a comment` | `invalid instruction mnemonic 'a'` | `;` separates statements, so `a comment` was read as a second instruction. Use `#` |
| `push eax` | `instruction requires: Not 64-bit mode` | `push` cannot push 32 bits in 64-bit mode; use `push rax` |
| `mov rax, 1` with no `.intel_syntax noprefix` | `unknown use of instruction mnemonic without a size suffix` | the file was read as AT&T syntax (Appendix B §B.9) |
| two labels called `foo` | `symbol 'foo' is already defined` | each label may be defined once |

Read the **first** error first: later ones are often a consequence of it. An error stops the object file from being written, so there is nothing to link.

**A missing name is not an assembler error.** `jmp nowhere` assembles without complaint: the assembler assumes `nowhere` is defined in some other file and leaves a note for the linker (Chapter 24). The mistake appears one step later, as `ld`'s `undefined reference to 'nowhere'`.

**Some mistakes are not reported at all.** `llvm-mc` is more lenient than NASM, and I found three silent ones:

- `mov al, 300` assembles to `mov al, 0x2c`: 300 does not fit in a byte, and the assembler **truncates it to 44** without a word (Chapter 3's overflow, at assembly time). NASM warns about this.
- A missing closing bracket, `mov rax, [rip + x`, is accepted and means the same as `mov rax, [rip + x]`.
- A three-operand `add rax, [rip + x], 3` assembles (to an instruction from Intel's newest extension, APX, that most CPUs cannot run yet), although the book's `add` has two operands.

So an assembler that says nothing is not proof that the line means what you meant. When a result looks wrong, look at what was produced: `llvm-objdump -d -M intel x.o` (Appendix E §E.4) or `llvm-mc --show-encoding`.

**Errors versus bugs.** An *error* is something the assembler or linker refuses. A *bug* is a program that assembles and links and still does the wrong thing, like the broken programs at the end of each chapter. Errors are cheap; they stop you at once. Bugs are what the debugger is for (§2.8).

## 2.4 Observe: look inside the executable

> **Cheat sheet.** Appendix E §E.4: `objdump`, `readelf`, `nm`, and friends, each with the flags that matter.

> **Look it up.** `man objdump` and the [objdump manual](https://sourceware.org/binutils/docs/binutils/objdump.html) explain `-d` (disassemble) and `-M intel`; `man readelf` / [readelf](https://sourceware.org/binutils/docs/binutils/readelf.html) explains `-h` (file header).

The assembler turned your readable text into numbers. See them:

<!-- run: objdump -d -M intel hello | sed -n '/<_start>:/,$p' -->
```console
$ objdump -d -M intel hello
0000000000401000 <_start>:
  401000:	48 c7 c0 01 00 00 00 	mov    rax,0x1
  401007:	48 c7 c7 01 00 00 00 	mov    rdi,0x1
  40100e:	48 c7 c6 00 20 40 00 	mov    rsi,0x402000
  401015:	48 c7 c2 0e 00 00 00 	mov    rdx,0xe
  40101c:	0f 05                	syscall
  40101e:	48 c7 c0 3c 00 00 00 	mov    rax,0x3c
  401025:	48 c7 c7 00 00 00 00 	mov    rdi,0x0
  40102c:	0f 05                	syscall
```

The middle column is the machine code in hexadecimal; the right column is the assembly again. Three things to notice:

- `syscall` is just two bytes: `0f 05`.
- Our message lives at address `0x402000` and its length is `0xe` (14).
- Each `mov` is 7 bytes: `48` (the "64-bit" prefix), `c7` (the opcode for "move a 32-bit constant, sign-extended to 64 bits"), a register code, then the 4-byte constant. A different assembler may pick a shorter encoding for the same instruction: NASM would write `mov eax, 1` as the 5 bytes `b8 01 00 00 00`, because writing `eax` also clears the upper half of `rax`. The effect is the same. Chapter 4 covers register sizes.

Also try `readelf -h hello` and look at `Entry point address`: it matches the address of `_start`.

## 2.5 Guided exercises

1. Change the message to include your name. Do you have to change anything else? (Why not?)
2. Change the exit status in `rdi` to `42`, rebuild, run, then type `echo $?`. What does the shell print? That `$?` is the exit status your program handed to the kernel.
3. Remove the second `syscall` (the one after `mov rdi, 0`) and run. What happens, and why? Explain it using Chapter 1's description of the CPU. (Hint: run it in the debugger until it crashes and use `x/i $rip` in GDB, or `disassemble -c 1` in LLDB. What is the CPU trying to execute after your last instruction?)

## 2.6 Independent challenge

Make the program print two lines, "Hello" and "World", using two separate `write` calls. Use only what is in this chapter.

## 2.7 Broken program

[`debugging/broken/02-wrong-length/`](../../debugging/broken/02-wrong-length/) contains a version that prints extra junk after the greeting.

Build it, run it through `od -c` (which shows every byte), and write a short root-cause explanation: *which line is wrong, and why does the extra output appear?* Do not just fix it; say why it behaved that way.

**A second broken program, for anyone who knows 32-bit assembly:** [`debugging/broken/02-int80-wrong-table/`](../../debugging/broken/02-int80-wrong-table/) is a 64-bit program that should print the greeting and exit with status 3. It prints nothing and exits with status 0. Find out why (hint: run it under `strace` (§2.8) and look at the first lines; then compare the system call numbers in `unistd_32.h` and `unistd_64.h`, and use the debugger to see *where* the program ends).

## 2.8 Debugger first steps: LLDB

> **Cheat sheet.** Appendix E §E.2 (LLDB commands, including several surprises for assembly programs) and §E.1 (the same commands in GDB).

`objdump` shows the program at rest. A **debugger** lets you run it one instruction at a time and watch the registers change. This book uses **LLDB**, the debugger of the LLVM project (the same family as `llvm-mc`). **GDB**, the GNU debugger, does the same job; Appendix E has every command in both, side by side, and a table at the end of this section translates the ones used here. We assembled with `-g`, which lets the debugger show our source lines and labels.

> **Look it up.** [LLDB tutorial](https://lldb.llvm.org/use/tutorial.html) and the [GDB-to-LLDB command map](https://lldb.llvm.org/use/map.html). Inside LLDB, `help`, `help breakpoint`, and `help register read` work offline.

Start it and stop at the very first instruction:

```console
$ lldb ./hello
(lldb) process launch --stop-at-entry
Process 276485 launched: '/home/.../hello' (x86_64)
(lldb) register read rip
     rip = 0x0000000000401000  hello`_start
```

`--stop-at-entry` pauses the program before its first instruction runs. (The more familiar `breakpoint set -n _start` followed by `run` does *not* work well for assembly: LLDB tries to skip a function's "prologue" and stops one instruction late, and a breakpoint at the exact entry address is never hit. Appendix E §E.2 shows both.) Now step with `si` ("step one instruction"; the long form is `thread step-inst`). LLDB prints the source line it is *about to run*, marked with an arrow:

```console
(lldb) si
Process 276485 stopped
* thread #1, name = 'hello', stop reason = instruction step into
    frame #0: 0x0000000000401007 hello`_start at hello.asm:15
   14  	    mov rax, 1              # system call number 1 = write
-> 15  	    mov rdi, 1              # file descriptor 1 = standard output
   16  	    mov rsi, offset message # address of the bytes to write
(lldb) si
(lldb) si
(lldb) register read rax rdi rsi
     rax = 0x0000000000000001
     rdi = 0x0000000000000001
     rsi = 0x0000000000402000  message
```

(I abbreviated the stop messages after the first; each `si` prints one.) Three instructions ran, and three registers hold the values we gave them. `rip` also advanced each step (`0x401000`, `0x401007`, `0x40100e`, ...): that is Chapter 1's fetch-decode-execute cycle, made visible.

Now look at memory, using `x` ("examine"; LLDB accepts the same `x/NFU` form as GDB):

```console
(lldb) x/s &message
0x00402000: "Hello, world!\n,"
(lldb) x/14xb &message
0x00402000: 0x48 0x65 0x6c 0x6c 0x6f 0x2c 0x20 0x77
0x00402008: 0x6f 0x72 0x6c 0x64 0x21 0x0a
```

`x/14xb` means "show 14 values, in hex, as bytes". There is your text as numbers: `0x48` is `H`, `0x65` is `e`, and `0x0a` is the newline.

Look closely at the `x/s` line. It printed a stray `,` after the newline. (The extra character is whatever byte happens to follow `message` in memory, so on your machine it may be a different character, or several, depending on what comes after.) `x/s` keeps reading until it finds a zero byte, and our message has no zero byte after it, so it ran into the next bytes in memory. The computer does not know where your string ends; only a length or a terminator tells it. This is the very effect behind the broken program in §2.7.

Finally, step over the `syscall`:

```console
(lldb) si
(lldb) si
Hello, world!
-> 20  	    mov rax, 60             # system call number 60 = exit
```

The greeting appears when the kernel runs `write`. Type `quit` to leave.

| LLDB | GDB | Meaning |
|---|---|---|
| `process launch --stop-at-entry` | `break _start` then `run` | start the program, paused at its first instruction |
| `si` (`thread step-inst`) | `stepi` | execute one instruction |
| `register read rax rdi` | `info registers rax rdi` | show registers |
| `x/NFU ADDR` | `x/NFU ADDR` | examine memory: count N, format F (`x` hex, `s` string, `i` instruction), unit U (`b` byte) |
| `disassemble -c 3` | `x/3i $pc` | show the next instructions |
| `quit` | `quit` | exit |

> **Syntax note.** Both debuggers print disassembly in AT&T syntax by default (for example `mov $0x1,%rax`). In LLDB run `settings set target.x86-disassembly-flavor intel`; in GDB, `set disassembly-flavor intel`. We return to the two syntaxes in Chapter 25.

### Watching the system calls with `strace`

The debugger shows you *instructions*. Sometimes the question is simpler: *what did my program ask the kernel to do?* The tool **`strace`** runs a program and prints every system call it makes, with the arguments and the result:

```console
$ strace -o trace.txt ./hello
Hello, world!
$ cat trace.txt
execve("./hello", ["./hello"], 0x7fff3bc48ce0 /* 45 vars */) = 0
write(1, "Hello, world!\n", 14)         = 14
exit(0)                                 = ?
+++ exited with 0 +++
```

Read each line as `name(arguments) = result`:

- `execve(...)` is the shell asking the kernel to start your program (Chapter 1); the number in it varies.
- `write(1, "Hello, world!\n", 14) = 14` is **your** `write`: file descriptor 1, the bytes, and a count of 14. It returned 14, the number of bytes written. This is exactly the `rax = 1`, `rdi = 1`, `rdx = 14` that you set up by hand.
- `exit(0) = ?` is your `exit`. The result is `?` because the call never returns.

Two practical points. `strace` prints to **standard error**, so its lines can get mixed in with the program's own output; `-o trace.txt` writes the trace to a file instead. And your program made *exactly three* calls: only the ones you wrote. A program written in C makes dozens before it even does its work: a six-line C program that calls `printf` made 35 system calls when I tried it, because the C runtime starts up first (memory, libraries, and so on).

`strace` also decodes failures. A call that fails returns `-1` with the error's name, such as `open("/no/such/file", O_RDONLY) = -1 ENOENT (No such file or directory)` (the raw value in `rax` is `-2`; Appendix D §D.4). Two layers are at work. The **kernel** reports failure by returning the negated error number (`-2` is `-ENOENT`) in `rax`, which is what your assembly program sees. The **C library** wrapper (`open()` in libc) checks for that, stores the positive number (`2`) in a variable called `errno`, and returns `-1`. `strace` prints the C-library style `-1 ENOENT` because that is the form programmers know. And for the 32-bit program from the previous section, it announces the mode:

```console
$ strace -o trace.txt ./hello32
$ cat trace.txt
execve("./hello32", ["./hello32"], 0x7ffe4a25a120 /* 45 vars */) = 0
[ Process PID=113807 runs in 32 bit mode. ]
write(1, "Hello, world!\n", 14)         = 14
...
```

That one line is the answer to the second broken program in §2.7: run `strace` on it and you will see the mode message and an `exit(0)` with **no `write` at all**.

> **Look it up.** `man 1 strace` ([strace project](https://strace.io/)). Options and examples are in the cheat sheet, Appendix E §E.6. (A debugger can do part of the same job: GDB's `catch syscall write` stops at each `write`; also in §E.6.)

## 2.9 Documentation exercise

Open the manual page `man 2 write`. Find the signature of `write`, then match its three parameters to `rdi`, `rsi`, and `rdx` in our program. (The register assignment is not in that page; it is in the syscall ABI, which you will find in Chapter 23.)

## 2.10 Summary

- `llvm-mc` assembles, `ld` links, `make` runs the commands for you.
- A system call is a request to the kernel: put the number in `rax`, arguments in other registers, and run `syscall`.
- The executable is just machine code and data; `objdump` shows both.

## 2.11 Transfer

*Checked:* the code and results below come from `ch02` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

`print("Hello, world!")` in Python, `printf` in C, and `println!` in Rust all end up asking the kernel to write bytes. I ran each program under `strace` (§2.8) and looked at its `write` calls:

```text
python3 ch02_hello.py   write(1, "Hello, world!\n", 14)         = 14
C (printf)              write(1, "Hello, world!\n", 14)         = 14
Rust (println!)         write(1, "Hello, world!\n", 14)         = 14
Zig (std.debug.print)   writev(2, [{iov_base="Hello, world!\n", iov_len=14}], 1) = 14
```

The first three make exactly the call you wrote: file descriptor 1, the bytes, a count of 14. Zig's `std.debug.print` writes to standard error (descriptor 2) and uses the related system call `writev`, which hands the kernel a list of buffers; it is the same idea with a different call.

**OSE milestone:** none yet; Checkpoint A begins in Chapter 4.
