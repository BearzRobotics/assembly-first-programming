# Chapter 2 — Set Up and Run Your First Program

**Prerequisites:** Chapter 1; a Linux terminal (Windows users: WSL).

**By the end of this chapter you can:**
- Assemble, link, and run a small program using `nasm`, `ld`, and `make`.
- Say what each line of the example does (at first, as "magic words" we revisit later).
- Look inside the finished executable.

## 2.1 Tools

You need `nasm` (assembler), `ld` (linker), `make`, `gdb` (debugger), and `objdump`/`readelf` (inspection tools). On Ubuntu or WSL:

```console
$ sudo apt install nasm make binutils gdb
```

From the repository root, `make check-tools` lists any that are missing.

> **Look it up.** Each tool documents itself: `man nasm`, `man ld`, `info make`, `man objdump`. Online: [NASM manual](https://www.nasm.us/doc/), [GNU Make manual](https://www.gnu.org/software/make/manual/), [GDB manual](https://sourceware.org/gdb/current/onlinedocs/gdb.html), [GNU Binutils](https://sourceware.org/binutils/docs/binutils/). All of these are collected in [`reference/resources.md`](../../reference/resources.md).

## 2.2 The program

File: [`hello.asm`](hello.asm)

```nasm
global _start               ; make the label _start visible to the linker

section .data
message: db "Hello, world!", 10    ; 10 is the newline character
length:  equ $ - message            ; assembler computes the byte count

section .text
_start:
    mov rax, 1              ; system call number 1 = write
    mov rdi, 1              ; file descriptor 1 = standard output
    mov rsi, message        ; address of the bytes to write
    mov rdx, length         ; how many bytes
    syscall                 ; ask the kernel to do it

    mov rax, 60             ; system call number 60 = exit
    mov rdi, 0              ; exit status 0 = success
    syscall
```

### Build and run

```console
$ make
nasm -f elf64 -g -F dwarf -o hello.o hello.asm
ld -o hello hello.o
$ ./hello
Hello, world!
```

(Tested on Ubuntu 26.04, x86-64, NASM and binutils from the distribution packages.)

## 2.3 What just happened

**Two steps.** `nasm` turns `hello.asm` into an **object file** (`hello.o`) containing machine code. `ld`, the **linker**, turns the object file into a runnable **executable**. Chapter 19 explains why there are two steps. The `Makefile` just records these two commands so you do not retype them; `make` reruns only what changed.

**Reading the source.** Each line is `label: instruction operands ; comment`. Everything after `;` is a comment for humans.

- `section .data` and `section .text` split the program into data (things the program reads) and code (instructions).
- `db` ("define bytes") places the bytes of the text and a newline into memory. `message` is a **label**: a name for the address where they start.
- `equ $ - message` makes `length` equal to the number of bytes since `message`. `$` means "here". The assembler computes it; no byte is stored.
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
> - `mov` and `syscall`: Intel manual Volume 2, or [mov](https://www.felixcloutier.com/x86/mov) / [syscall](https://www.felixcloutier.com/x86/syscall) (an unofficial but convenient copy).
> - `db`: [NASM 3.2.1](https://www.nasm.us/doc/nasm03.html#section-3.2.1). `equ`: [3.2.4](https://www.nasm.us/doc/nasm03.html#section-3.2.4). `section`: [8.3](https://www.nasm.us/doc/nasm08.html#section-8.3). `global`: [8.7](https://www.nasm.us/doc/nasm08.html#section-8.7).

**Boilerplate for now.** `global _start` and the section lines are ceremony you can copy. `_start` is where Linux begins running your program; we explain sections and symbols properly in Chapter 19.

> **Which registers, which numbers?** These come from the Linux system-call ABI, not from the CPU itself. You will learn to look them up yourself in Chapter 18.

## 2.4 Observe: look inside the executable

> **Look it up.** `man objdump` and the [objdump manual](https://sourceware.org/binutils/docs/binutils/objdump.html) explain `-d` (disassemble) and `-M intel`; `man readelf` / [readelf](https://sourceware.org/binutils/docs/binutils/readelf.html) explains `-h` (file header).

The assembler turned your readable text into numbers. See them:

```console
$ objdump -d -M intel hello
0000000000401000 <_start>:
  401000:	b8 01 00 00 00       	mov    eax,0x1
  401005:	bf 01 00 00 00       	mov    edi,0x1
  40100a:	48 be 00 20 40 00 00 	movabs rsi,0x402000
  401011:	00 00 00
  401014:	ba 0e 00 00 00       	mov    edx,0xe
  401019:	0f 05                	syscall
  40101b:	b8 3c 00 00 00       	mov    eax,0x3c
  401020:	bf 00 00 00 00       	mov    edi,0x0
  401025:	0f 05                	syscall
```

The middle column is the machine code in hexadecimal; the right column is the assembly again. Three things to notice:

- `syscall` is just two bytes: `0f 05`.
- Our message lives at address `0x402000` and its length is `0xe` (14).
- The tool shows `eax` where we wrote `rax`. `eax` is the lower half of `rax`; writing it also clears the upper half, so the shorter encoding does the same job. This is why a small number loads into the shorter form. Chapter 4 covers register sizes.

Also try `readelf -h hello` and look at `Entry point address`: it matches the address of `_start`.

## 2.5 Guided exercises

1. Change the message to include your name. Do you have to change anything else? (Why not?)
2. Change the exit status in `rdi` to `42`, rebuild, run, then type `echo $?`. What does the shell print? That `$?` is the exit status your program handed to the kernel.
3. Remove the second `syscall` (the one after `mov rdi, 0`) and run. What happens, and why? Explain it using Chapter 1's description of the CPU. (Hint: run it in GDB until it crashes and use `x/i $rip`. What is the CPU trying to execute after your last instruction?)

## 2.6 Independent challenge

Make the program print two lines, "Hello" and "World", using two separate `write` calls. Use only what is in this chapter.

## 2.7 Broken program

[`debugging/broken/02-wrong-length/`](../../debugging/broken/02-wrong-length/) contains a version that prints extra junk after the greeting.

Build it, run it through `od -c` (which shows every byte), and write a short root-cause explanation: *which line is wrong, and why does the extra output appear?* Do not just fix it; say why it behaved that way.

## 2.8 GDB first steps

`objdump` shows the program at rest. **GDB**, the GNU debugger, lets you run it one instruction at a time and watch the registers change. We assembled with `-g -F dwarf`, which lets GDB show our source lines and labels.

> **Look it up.** [Starting](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Starting.html), [Breakpoints](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Set-Breaks.html), [Continuing and Stepping](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Continuing-and-Stepping.html) (`stepi`), [Registers](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Registers.html) (`info registers`), [Examining Memory](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Memory.html) (`x`). Inside GDB, `help break`, `help stepi`, `help x` work offline.

Start it and stop at the first instruction:

```console
$ gdb -q ./hello
(gdb) break _start
Breakpoint 1 at 0x401000: file hello.asm, line 12.
(gdb) run
Breakpoint 1, _start () at hello.asm:12
12	    mov rax, 1              ; system call number 1 = write
```

A **breakpoint** pauses the program at a chosen place. The line shown has *not run yet*. Look at the instruction pointer, then step with `stepi` ("step one instruction"):

```console
(gdb) info registers rip
rip            0x401000            0x401000 <_start>
(gdb) stepi
13	    mov rdi, 1              ; file descriptor 1 = standard output
(gdb) stepi
14	    mov rsi, message        ; address of the bytes to write
(gdb) stepi
15	    mov rdx, length         ; how many bytes
(gdb) info registers rax rdi rsi
rax            0x1                 1
rdi            0x1                 1
rsi            0x402000            4202496
```

Three instructions ran, and three registers hold the values we gave them. `rip` also advanced each step: that is Chapter 1's fetch-decode-execute cycle, made visible.

Now look at memory, using `x` ("examine"):

```console
(gdb) x/s &message
0x402000 <message>:	"Hello, world!\n,"
(gdb) x/14xb &message
0x402000 <message>:	0x48	0x65	0x6c	0x6c	0x6f	0x2c	0x20	0x77
0x402008:	0x6f	0x72	0x6c	0x64	0x21	0x0a
```

`x/14xb` means "show 14 values, in hex, as bytes". There is your text as numbers: `0x48` is `H`, `0x65` is `e`, and `0x0a` is the newline.

Look closely at the `x/s` line. It printed a stray `,` after the newline. `x/s` keeps reading until it finds a zero byte, and our message has no zero byte after it, so it ran into the next bytes in memory. The computer does not know where your string ends; only a length or a terminator tells it. This is the very effect behind the broken program in §2.7.

Finally, step over the `syscall`:

```console
(gdb) stepi
16	    syscall                 ; ask the kernel to do it
(gdb) stepi
Hello, world!
18	    mov rax, 60             ; system call number 60 = exit
```

The greeting appears when the kernel runs `write`. Type `quit` to leave.

| Command | Meaning |
|---|---|
| `break LABEL` | pause at a label |
| `run` | start the program |
| `stepi` | execute one instruction |
| `info registers [names]` | show registers |
| `x/NFU ADDR` | examine memory: count N, format F (`x` hex, `s` string, `i` instruction), unit U (`b` byte) |
| `quit` | exit GDB |

> **Syntax note.** GDB prints disassembly in AT&T syntax by default (for example `add %al,(%rax)`). Run `set disassembly-flavor intel` to match this book. We return to the two syntaxes in Chapter 20.

## 2.9 Documentation exercise

Open the manual page `man 2 write`. Find the signature of `write`, then match its three parameters to `rdi`, `rsi`, and `rdx` in our program. (The register assignment is not in that page; it is in the syscall ABI, which you will find in Chapter 18.)

## 2.10 Summary

- `nasm` assembles, `ld` links, `make` runs the commands for you.
- A system call is a request to the kernel: put the number in `rax`, arguments in other registers, and run `syscall`.
- The executable is just machine code and data; `objdump` shows both.

## 2.11 Transfer

`print("Hello, world!")` in Python, `printf` in C, and `println!` in Rust all end up executing a `write` system call like the one you just wrote.

**OSE milestone:** none yet; Checkpoint A begins in Chapter 4.
