# Chapter 31 — Where to Go Next

**Prerequisites:** the whole book, but above all Chapters 2 (the first executable), 16 (data-oriented design), 22 and 23 (debugging and documentation), and the four capstones, 27 (BIOS), 28 (UEFI), 29 (Arduino) and 30 (RISC-V). This is the last chapter. It has little new code. It asks you to look at what you have, and to take the habits of the book to the next machine, the next manual and the next language.

**By the end of this chapter you can:**
- Take a machine you have never seen and answer **six questions** about it from its documentation, in an afternoon.
- Read the **same small function** as machine code on x86-64, RISC-V, AArch64, AVR, 32-bit ARM and MIPS, and say what is the same and what is not.
- Write down what a new instruction set **promises** (from its manual) and **verify** it (by assembling and reading the bytes).
- Put assembly inside **C, Rust and Zig** programs, call assembly from Zig, and lay out the 52-byte record of Chapter 12 in all three.
- Say which of this book's data structures each of those languages gives you, and which you must write.
- Choose a **next project** that this book has prepared you for.

<!-- diagrams: 5 -->

## 31.1 What the book was for

Every chapter of this book has done one thing under different clothes: it asked **what the machine really does**, answered from the documentation, and checked the answer by experiment. The x86-64 Linux chapters did it in a process that the kernel runs. The capstones did it on a PC's BIOS (Chapter 27), on UEFI firmware (Chapter 28), on an 8-bit microcontroller (Chapter 29) and on a RISC-V computer (Chapter 30). The instruction sets, the memory maps and the ways of doing input and output were all different. The **method** was the same each time, and a method is what you take with you.

This chapter writes the method down, runs it on one machine the book never touched, and then looks at what comes after: the languages you are heading for (the book was written so that Zig would feel familiar), and some projects.

> **What was and was not tested.** Everything in this chapter that says *"prints"* was run, on x86-64 Linux, with the programs in this directory and in the earlier chapters; the tables below are pinned to them (the tests fail if a fact here stops being true). The AArch64, 32-bit ARM and MIPS programs were **assembled, linked and disassembled, but never run**: this machine has no ARM or MIPS computer and no emulator for them. Where a statement about those machines comes from a manual and not from an experiment, the text says so.

## 31.2 The six questions

To get started on any machine, ask:

```text
      +-------------------------------------------------------------------------------+
      |  1  What is the UNIT OF EXECUTION, and where does my code START?              |
      |  2  What are the REGISTERS, and how wide are they?                            |
      |  3  What MEMORY is there: how many address spaces, and what is at which       |
      |     address?                                                                  |
      |  4  How do I do INPUT AND OUTPUT, and how do I stop?                          |
      |  5  What is the CALLING CONVENTION: where do arguments go, and who saves what?|
      |  6  What TOOLS assemble, link, run and debug it, and where is the MANUAL?     |
      +-------------------------------------------------------------------------------+
```

None of these is hard to answer. The skill is asking all six *before* writing code, and finding each answer in the primary document (§31.8) instead of in somebody's tutorial. Chapter 2 answered them for x86-64 Linux without saying so: a process, `_start`, 16 registers of 64 bits, a virtual address space, the `syscall` instruction, and `llvm-mc`, `ld` and `lldb`. Here are the four machines of this book side by side. Each cell is a fact that one of the earlier chapters demonstrated, and the tests run the commands that print it.

## 31.3 Questions 1 and 2: where does it start, and what does it have?

| | **x86-64 Linux** (Ch. 2) | **x86-64 UEFI** (Ch. 28) | **AVR, Arduino Uno** (Ch. 29) | **RISC-V, QEMU `virt`** (Ch. 30) |
|---|---|---|---|---|
| **Unit of execution** | a process, started by the kernel from an ELF file | an application (a PE32+ file) started by the firmware | the whole chip: no operating system | the whole machine, started by QEMU's boot ROM |
| **Where it starts** | `_start`, entry `0x401000` | `efi_main(rcx = image handle, rdx = System Table)`, entry RVA `0x1000` | the reset vector at address 0: a `jmp` to the program | `_start`, entry `0x80000000` |
| **Registers** | 16 of 64 bits (`rax` ... `r15`) | the same 16 | 32 of **8** bits (`r0` ... `r31`), used as 16-bit pairs (`X`, `Y`, `Z`) | 32 of 64 bits (`x0` ... `x31`, ABI names `a0`, `sp`, ...), `x0` always reads 0 |
| **Flags register** | yes (`rflags`) | yes | yes (`SREG`) | **no** |
| **Instruction size** | 1 to 15 bytes | 1 to 15 bytes | 2 or 4 bytes | 4 bytes (2 with the compressed extension, which the book does not use) |

The commands that print these facts (the tests run them, and each one must print what the table says):

<!-- expect: llvm-readelf -h ../02-first-executable/hello | grep 'Entry point' => 0x401000 -->
<!-- expect: objdump -p ../28-uefi/hello.efi | grep -E 'AddressOfEntryPoint|ImageBase|Subsystem' => 0000000140000000 -->
<!-- expect: objdump -p ../28-uefi/hello.efi | grep Subsystem | grep -v Version => (EFI application) -->
<!-- expect: llvm-objdump -d --mcpu=atmega328p ../29-arduino/hello.elf | grep -o 'jmp.*' | tr '\t' ' ' | head -1 => jmp 0x4 -->
<!-- expect: llvm-readelf -h ../30-riscv/hello.elf | grep 'Entry point' => 0x80000000 -->

```console
$ llvm-readelf -h ../02-first-executable/hello | grep 'Entry point'      # Linux: 0x401000
$ objdump -p ../28-uefi/hello.efi | grep -E 'ImageBase|Subsystem'         # UEFI: ImageBase 0000000140000000, (EFI application)
$ llvm-objdump -d --mcpu=atmega328p ../29-arduino/hello.elf               # AVR: address 0 holds "jmp 0x4"
$ llvm-readelf -h ../30-riscv/hello.elf | grep 'Entry point'              # RISC-V: 0x80000000
```

Two of those rows are worth a moment. The **entry point** is the first thing every platform needs and every platform answers differently: the kernel chooses a start address for a program that has an ELF header (Chapter 24), the firmware calls a function with two arguments, the microcontroller jumps to address 0 and finds a table of jumps (Chapter 29's *vector table*), and the RISC-V machine has no program but the one you gave it, placed by a linker script at the address QEMU starts it from. And the **flags register** is a design choice: x86 and AVR set flags as a side effect of arithmetic and then branch on them; RISC-V has none and branches by comparing two registers directly (`beq`, `blt`). When you meet a new instruction set, whether it has flags tells you how its conditional code will look.

## 31.4 The same function, four instruction sets (and two more)

To feel the differences, take the smallest function there is: `add3(a, b, c)` returns `a + b + c`. The directory has one version per instruction set (`add3.x86_64.s`, `add3.riscv64.s`, `add3.aarch64.s`, `add3.avr.s`, `add3.arm.s`, `add3.mips.s`). The script `isa.sh` is the whole method in five lines: assemble with `llvm-mc` for the right target, pull out the `.text` bytes with `llvm-objcopy`, and print them.

<!-- listing: isa.sh:12-19 -->
```sh
  *) echo "usage: isa.sh x86_64|riscv64|aarch64|avr|arm|mips" >&2; exit 2 ;;
esac
llvm-mc -filetype=obj $T "add3.$1.s" -o "add3.$1.o" || exit 1
llvm-objcopy -O binary -j .text "add3.$1.o" "add3.$1.bin"
n=$(wc -c < "add3.$1.bin")
echo "$1: $n bytes: $(xxd -p "add3.$1.bin" | tr -d '\n')"
[ "$2" = "-d" ] && llvm-objdump -d $D "add3.$1.o" | sed -n '/<add3>:/,$p' | sed 's/^ *//' | cut -c1-70
exit 0
```

<!-- run: ./isa.sh x86_64 -d -->
```console
$ ./isa.sh x86_64 -d
x86_64: 6 bytes: 8d043701d0c3
0000000000000000 <add3>:
0: 8d 04 37                     	lea	eax, [rdi + rsi]
3: 01 d0                        	add	eax, edx
5: c3                           	ret
```

<!-- run: ./isa.sh riscv64 -d -->
```console
$ ./isa.sh riscv64 -d
riscv64: 12 bytes: 3b05b5003b05c50067800000
0000000000000000 <add3>:
0: 00b5053b     	addw	a0, a0, a1
4: 00c5053b     	addw	a0, a0, a2
8: 00008067     	ret
```

<!-- run: ./isa.sh aarch64 -d -->
```console
$ ./isa.sh aarch64 -d
aarch64: 12 bytes: 0000010b0000020bc0035fd6
0000000000000000 <add3>:
0: 0b010000     	add	w0, w0, w1
4: 0b020000     	add	w0, w0, w2
8: d65f03c0     	ret
```

<!-- run: ./isa.sh avr -d -->
```console
$ ./isa.sh avr -d
avr: 10 bytes: 860f971f840f951f0895
00000000 <add3>:
0: 86 0f        	add	r24, r22
2: 97 1f        	adc	r25, r23
4: 84 0f        	add	r24, r20
6: 95 1f        	adc	r25, r21
8: 08 95        	ret
```

<!-- run: ./isa.sh arm -d -->
```console
$ ./isa.sh arm -d
arm: 12 bytes: 010080e0020080e01eff2fe1
00000000 <add3>:
0: e0800001     	add	r0, r0, r1
4: e0800002     	add	r0, r0, r2
8: e12fff1e     	bx	lr
```

<!-- run: ./isa.sh mips -d -->
```console
$ ./isa.sh mips -d
mips: 12 bytes: 0085102103e0000800461021
00000000 <add3>:
0: 00 85 10 21  	addu	$2, $4, $5
4: 03 e0 00 08  	jr	$ra
8: 00 46 10 21  	addu	$2, $2, $6
```

The same bytes, drawn with the instruction boundaries (each box is one instruction; the byte order is the order in memory):

```text
 x86-64   (6 bytes, three instructions of 3, 2 and 1 byte: variable length)
          +------------+------+----+
          | 8d 04 37   |01 d0 | c3 |    lea eax,[rdi+rsi]  |  add eax,edx  |  ret
          +------------+------+----+
 RISC-V   (12 bytes, three instructions of 4: fixed length, little endian)
          +-------------+-------------+-------------+
          | 3b 05 b5 00 | 3b 05 c5 00 | 67 80 00 00 |    addw a0,a0,a1 | addw a0,a0,a2 | ret
          +-------------+-------------+-------------+
 AArch64  (12 bytes, three of 4)
          +-------------+-------------+-------------+
          | 00 00 01 0b | 00 00 02 0b | c0 03 5f d6 |    add w0,w0,w1  | add w0,w0,w2  | ret
          +-------------+-------------+-------------+
 AVR      (10 bytes, five instructions of 2: a 16-bit sum on an 8-bit machine needs add, then add with carry)
          +-------+-------+-------+-------+-------+
          | 86 0f | 97 1f | 84 0f | 95 1f | 08 95 |    add r24,r22 | adc r25,r23 | add r24,r20 | adc r25,r21 | ret
          +-------+-------+-------+-------+-------+
```

Read it as a reader who has done Chapters 3 to 5. **The answer is the same and the machine code is nothing alike.** The x86 version is the shortest (6 bytes) because one instruction, `lea`, can add two registers into a third and its encoding is compact; the price is a variable-length encoding that the processor has to decode byte by byte (Chapter 4). RISC-V and AArch64 spend 4 bytes on every instruction, fixed, so the decoder is simple, and they have *three-operand* arithmetic (`addw a0, a0, a1` names a destination and two sources) where x86's `add` overwrites its first operand. AVR is an 8-bit machine: its `int` here is 16 bits (the AVR compiler's convention, and the reason this version differs: it is `short`-sized), so the sum takes four instructions, a pair of *add* and *add with carry*, which are the `adc` of Chapter 4 doing the job it was invented for. And the 32-bit ARM version has **conditional execution** and a `bx lr` return where MIPS has a **delay slot**: the instruction after `jr $ra` runs *before* the jump takes effect, which is why the last `addu` of the MIPS version sits after the return.

None of that is a thing to memorise. It is a thing to *notice*, and the six questions tell you what to notice.

## 31.5 Question 3: memory

The four machines have four different ideas of what an address is.

```text
 x86-64 Linux (virtual; the kernel decides)          UEFI (physical, as the firmware set it up)
 0xffff...  +--------------------+  kernel             a memory map the firmware gives you:
            |  (not yours)       |                     GetMemoryMap returns descriptors (Chapter 28)
 0x7fff...  +--------------------+                     of types: conventional, boot services code,
            |  the stack         |                     runtime services, MMIO, ...
            |  (grows down)      |                     Your program is loaded at ImageBase 0x140000000
            |  ...               |                     (a hint: it may be moved)
 0x00401000 +--------------------+  .text  (entry)
            | your program       |
 0x00400000 +--------------------+

 AVR ATmega328P: THREE separate address spaces         RISC-V QEMU virt (physical; the machine's own map)
   flash  (code)  0x0000 ... 0x7FFF  (32 KiB)           0x00001000  boot ROM (jumps to RAM)
   SRAM   (data)  0x0100 ... 0x08FF  (2 KiB)            0x00100000  test finisher (power off)
   I/O and registers  0x00 ... 0xFF                     0x02000000  CLINT (timer)
   the registers (r0 ... r31) are ALSO at 0x00-0x1F     0x0c000000  PLIC (interrupts)
   code in flash is read with lpm, not a load           0x10000000  UART (NS16550)
                                                        0x80000000  RAM, where your program is linked
```

Three facts from the diagram are checked by the tests against the earlier chapters' files: the Uno's SRAM ends at `0x08FF`, the RISC-V UART is at `0x10000000`, and the RISC-V test finisher takes `0x5555` to power the machine off.

<!-- expect: grep RAMEND ../29-arduino/avr.inc | head -1 => 0x08FF -->
<!-- expect: grep -o 'UART at 0x10000000' ../30-riscv/hello.S => 0x10000000 -->
<!-- expect: grep -o '0x5555' ../30-riscv/hello.S | head -1 => 0x5555 -->

What to take from it: **the memory map is part of the machine, and on bare machines it is the first page of the manual.** On Linux the kernel hides it behind virtual memory, and a mistake gives a segmentation fault. On the Uno and on RISC-V the *same* load instruction reaches RAM, a device register or nothing at all, depending on the address, and a mistake gives silence (Chapter 29's broken vector table) or a trap (Chapter 30's `mcause` 5). When you meet a new machine, find its memory map before anything else.

## 31.6 Question 4: input, output and stopping

| | x86-64 Linux | x86-64 UEFI | AVR | RISC-V (`virt`) |
|---|---|---|---|---|
| **Output** | `write` system call: `rax` = 1, `syscall` | `ConOut->OutputString(ConOut, ucs2_string)`: a function pointer in a table | write a byte to the UART data register `UDR0` (after waiting for `UDRE0`) | write a byte to the UART at `0x10000000` (after the line status register says it can take one) |
| **How you ask** | an instruction: the kernel is called | an indirect call through a table | a store to a register in the I/O space | a store to a device in the memory map |
| **Stopping** | `exit` system call (60) | return from `efi_main`, or `ResetSystem` | nothing to stop: `cli` and `sleep`, or loop forever | write `0x5555` to the test finisher |

The manual page that lists the first row for *every* Linux architecture is `man 2 syscall`. Its table is the answer to question 4 for any CPU Linux runs on. Here are four of its lines, which the tests print:

<!-- expect: MANWIDTH=100 man -P cat 2 syscall | grep -E '^ +arm64 ' => svc #0 -->
<!-- expect: MANWIDTH=100 man -P cat 2 syscall | grep -E '^ +riscv ' => ecall -->
<!-- expect: MANWIDTH=100 man -P cat 2 syscall | grep -E '^ +x86-64 ' => syscall -->

```console
$ man 2 syscall           # "Architecture calling conventions", the first table
       arm64       svc #0                w8      x0   x1   -
       riscv       ecall                 a7      a0   a1   -
       x86-64      syscall               eax     rax  rdx  -        5
```

So on 64-bit ARM Linux the instruction is `svc #0`, the system call number is in `w8` and the result in `x0`; on RISC-V it is `ecall` with the number in `a7`. That is exactly what you need to turn Chapter 2's `hello.asm` into an AArch64 program, and §31.7 does.

## 31.7 A machine the book never touched: AArch64

The 64-bit ARM architecture runs in nearly every phone and in many laptops and servers, and this book has not mentioned it. Here is how the six questions are answered for it *from documentation alone*, as a reader would on day one.

1. **Unit of execution and start.** Linux on AArch64 starts a process from an ELF file, the same as x86-64 Linux: the entry point is `_start`. (Source: the ELF specification and the Linux kernel; nothing about the file format depends on the CPU except the `Machine` field, which is `AArch64`.)
2. **Registers.** 31 general-purpose registers `x0` ... `x30` of 64 bits, with the 32-bit halves named `w0` ... `w30`; `sp`; a zero register `xzr`/`wzr`; `x30` is the link register (the return address, what RISC-V calls `ra`). (Source: the Arm Architecture Reference Manual for A-profile.)
3. **Memory.** A virtual address space, as on x86-64 Linux; instructions that read and write memory are separate from arithmetic (`ldr`, `str`), as in RISC-V: a *load/store architecture*.
4. **I/O and exit.** `svc #0` with the system call number in `w8` (`write` = 64, `exit` = 93) and arguments in `x0` ... `x5`; this is in the `man 2 syscall` table of §31.6.
5. **Calling convention.** Arguments in `x0` ... `x7`, the result in `x0`, `x19` ... `x28` callee-saved, `x29` the frame pointer, `x30` the return address. (Source: *Procedure Call Standard for the Arm 64-bit Architecture*, AAPCS64.)
6. **Tools.** `llvm-mc -triple=aarch64-linux-gnu`, `ld.lld`, `llvm-objdump`: the same LLVM tools, with a different triple. You can assemble and link without owning an ARM machine; you cannot *run* the result without one (or an emulator, `qemu-aarch64`, which this machine does not have).

> **Look it up.** [Arm Architecture Reference Manual for A-profile](https://developer.arm.com/documentation/ddi0487/latest) (the instruction encodings and what each instruction does; look at the entry for `ADD (shifted register)`); [AAPCS64, the procedure call standard](https://github.com/ARM-software/abi-aa/blob/main/aapcs64/aapcs64.rst); `man 2 syscall` for the kernel interface. The book's rule of Chapter 23 applies: the primary document, and an experiment to check your reading.

The program is Chapter 2's `hello.asm` with the answers filled in: [`hello.aarch64.s`](hello.aarch64.s). Assembled, linked and disassembled here, and **not run**:

<!-- expect: llvm-readelf -h hello.aarch64 | grep Machine => AArch64 -->
<!-- expect: llvm-objdump -d hello.aarch64 | grep -c svc => 2 -->

```console
$ llvm-readelf -h hello.aarch64 | grep Machine
  Machine:                           AArch64
```

and its instructions (addresses removed; the text after `//` is `llvm-objdump`'s own note of the decimal value):

<!-- run: llvm-objdump -d --no-show-raw-insn hello.aarch64 | sed -n '/<_start>:/,$p' | tail -n +2 | sed 's/^ *[0-9a-f]*: *//' | tr '\t' ' ' | tr -s ' ' -->
```text
 mov x0, #0x1 // =1
 adr x1, 0x200120 <msg>
 mov x2, #0x13 // =19
 mov x8, #0x40 // =64
 svc #0
 mov x0, #0x7 // =7
 mov x8, #0x5d // =93
 svc #0
```

The first two lines are the `fd` and the buffer address; `adr` is PC-relative addressing, like `[rip + msg]`. The next two are the count and the system call number 64 (`write`). `svc #0` is the instruction that asks the kernel, the AArch64 `syscall`; the last three are `exit(7)`.

How do you *check* a guess when you cannot run the program? You check what the manual promises against what the assembler produced. The manual says `ADD (shifted register)` has this layout (bit 31 down to bit 0): `sf` (1 bit: 0 for a `w` register, 1 for `x`), `0 0 0 1 0 1 1`, `shift` (2 bits), `0`, `Rm` (5 bits), `imm6` (6 bits), `Rn` (5 bits), `Rd` (5 bits). Take the first instruction of `add3`, `add w0, w0, w1`, whose bytes are `00 00 01 0b` in memory, which is the word `0x0b010000`:

```text
   bit  31 30 29 28 27 26 25 24 23-22  21  20-16   15-10   9-5   4-0
        sf  op  S  0  1  0  1  1 shift   0   Rm     imm6    Rn    Rd
         0   0  0  0  1  0  1  1   00    0  00001  000000  00000 00000     = 0x0b010000
                                                  Rm = w1 ----^        Rn = w0, Rd = w0
```

The fields say: a 32-bit add (`sf` = 0), no shift, the second source is register 1, the first source and the destination are register 0. That is `add w0, w0, w1`. If you were *wrong* about the layout, you would have found out here, without a machine. Exercise 2 asks you to decode the second instruction the same way, with a small script. And the bytes are in memory order `00 00 01 0b` because AArch64 is little endian, like x86-64: Chapter 3's byte-order test, passed.

What you would do next on a real machine is the same as everywhere in this book: run it, and if it crashes, read the registers. The six questions got you to a program that is *probably* right; only a run says it is. This is the honest state of this section, and it is the honest state of most first attempts at a new machine.

## 31.8 Reading a manual as a skill

You have now read five kinds of document in this book. Where do the facts live?

| You want to know | The place | Example from the book |
|---|---|---|
| What an instruction does and how it is encoded | the **instruction set manual** | Intel SDM (Ch. 23), AVR Instruction Set Manual (Ch. 29), Arm ARM (§31.7), RISC-V ISA specification (Ch. 30) |
| Which registers a function may use and where arguments go | the **ABI document** | System V psABI (Ch. 9), Microsoft x64 (Ch. 28), AAPCS64 (§31.7), the RISC-V psABI (Ch. 30) |
| How the operating system or firmware is called | the **system interface**: `man 2 syscall`, the UEFI specification, the SBI specification | Ch. 2, 28, 30 |
| What is at which address on *this* chip or board | the **datasheet** or **board document**; QEMU's machine source for an emulated one | ATmega328P datasheet (Ch. 29), `virt` (Ch. 30) |
| What the assembler accepts | the **assembler manual** | LLVM and GNU assembler documentation (Ch. 2, App. B) |

A good reading order for a new document is: the table of contents (what exists), the **summary tables** (the register map, the instruction list, the memory map), then the *one* entry you need, then the errata or notes. Do not read it front to back. And always finish with an **experiment**: assemble the instruction and read the bytes (§31.7), or write the register and read it back. Chapter 23's rule stands: a document is a claim, and an experiment decides.

> **Look it up.** [RISC-V specifications](https://riscv.org/technical/specifications/), [UEFI specifications](https://uefi.org/specifications), [Microchip's ATmega328P datasheet](https://ww1.microchip.com/downloads/en/DeviceDoc/ATmega48A-PA-88A-PA-168A-PA-328-P-DS-DS40002061A.pdf), the [System V AMD64 psABI](https://gitlab.com/x86-psabi/x86-64-abi) and the [Arm Architecture Reference Manual](https://developer.arm.com/documentation/ddi0487/latest) are the five primary documents behind the five platforms of this chapter. This book cites blogs only where no official text covers the point.

## 31.9 The same ideas in C, Rust and Zig

You are heading for Zig, so this section checks, in real programs, that what the book taught is what those languages are built on. Everything here was compiled and run (`make -s -f ch31.mk ch31` in `reference/language-checks/`; versions: GCC 15.2, rustc 1.98.1, Zig 0.17.1).

**Inline assembly, with no runtime.** Chapter 2's program (write, then exit) in each language, with `_start` as the entry point and `syscall` as an inline-assembly instruction. All three print their line and exit with status 7. The inline-assembly syntax differs, and each is the same four statements: *the instruction, the output register, the input registers, and what the instruction destroys* (`rcx` and `r11`, as in Chapter 2's note on `syscall`).

```zig
fn sys3(n: usize, a: usize, b: usize, c: usize) usize {
    return asm volatile ("syscall"
        : [ret] "={rax}" (-> usize),
        : [n] "{rax}" (n), [a] "{rdi}" (a), [b] "{rsi}" (b), [c] "{rdx}" (c),
        : .{ .rcx = true, .r11 = true, .memory = true });
}
```

In C it is `__asm__ volatile("syscall" : "=a"(r) : "a"(n), "D"(a), "S"(b), "d"(c) : "rcx", "r11", "memory")`, in Rust `asm!("syscall", inlateout("rax") n => r, in("rdi") a, ..., out("rcx") _, out("r11") _)`. The programs are `ch31_inline.c`, `.rs` and `.zig`.

<!-- expect: grep -c 'inline asm exit status: 7' out/langs.txt => 3 -->

**The 52-byte record in three languages.** Chapter 12's `character` record, with C's layout: `extern struct` in Zig, `#[repr(C)]` in Rust, a plain `struct` in C. All three print the same offsets and the same size, 52 (49 bytes of fields and 3 of padding, Chapter 12 §12.2):

<!-- run: grep -E '^(C|Rust|Zig) +size' out/langs.txt -->
```text
C    size 52: xp 0 hp_max 4 hp_cur 6 name_len 8 name 9 class_id 41 level 42 scores 43
Rust size 52: xp 0 hp_max 4 hp_cur 6 name_len 8 name 9 class_id 41 level 42 scores 43
Zig  size 52: xp 0 hp_max 4 hp_cur 6 name_len 8 name 9 class_id 41 level 42 scores 43
```

Without `repr(C)` (Rust) or `extern` (Zig) the language **does not promise** the layout and may reorder the fields; on this record the size happens to come out the same, and nothing guarantees that on the next one (exercise 6 finds one where it does not). That is the single most useful sentence about structures in those two languages: *if the layout matters, because you share it with assembly or a file, say so*.

**Calling assembly from Zig.** [`callasm.zig`](callasm.zig) declares `extern fn add3(a: i32, b: i32, c: i32) callconv(.c) i32` and links the object `llvm-mc` built from `add3.x86_64.s`. The declaration is the contract, exactly as Chapter 25 said of C: Zig cannot check it against the assembly. If you declared `add3` with the wrong types, it would compile, link and compute something else.

<!-- run: ./callasm 2>&1 -->
```console
$ llvm-mc -filetype=obj -triple=x86_64-linux-gnu add3.x86_64.s -o add3.x86_64.o
add3(1, 2, 3) = 6; add3(-5, 2, 1) = -2
```

**The data structures of Chapters 15 to 20, in each language's standard library.** Each line below was produced by a program that really uses the type (`ch31_stdlib.zig`, `.rs`, `.c`):

| This book | Zig 0.17.1 | Rust 1.98 | C (libc) |
|---|---|---|---|
| dynamic array (Ch. 15) | `std.ArrayList` (unmanaged: pass the allocator to each call) | `Vec` | write it (Chapter 15's `vec`) |
| structure of arrays (Ch. 16) | `std.MultiArrayList` (`items(.xp)`, `swapRemove`) | separate `Vec`s (or a crate); `Vec::swap_remove` | write it (Chapter 16) |
| hash map (Ch. 17) | `std.StringHashMap`, `AutoHashMap` | `HashMap` (randomly keyed by default) | `hsearch`: one global table; write your own |
| binary heap (Ch. 18) | `std.PriorityQueue` | `BinaryHeap` (a *max* heap; `Reverse` for min) | write it |
| search tree (Ch. 18) | `std.Treap` (a randomized balanced tree) | `BTreeMap` (a B-tree) | write it |
| arena, pool (Ch. 19) | `std.heap.ArenaAllocator`, `std.heap.MemoryPool` | not in `std` (the `bumpalo` crate is the usual arena) | write it (`obstack` in glibc) |
| sorting and search (Ch. 20) | `std.sort.pdq`, `block`, `insertion`, `lowerBound` | `sort`, `sort_unstable`, `binary_search` | `qsort`, `bsearch` |
| bitset (Ch. 20) | `std.bit_set.DynamicBitSet` | write it (`u64` words) | write it |

<!-- run: grep -E '^(Zig (ArrayList|MultiArrayList|StringHashMap|PriorityQueue|ArenaAllocator|sort)|Rust (Vec|BinaryHeap|BTreeMap)|C qsort)' out/langs.txt -->
```text
Zig ArrayList: len 3, last 20
Zig MultiArrayList: after swapRemove(0) the xp column is { 250 }
Zig StringHashMap: isolde -> 2, missing -> null
Zig PriorityQueue: pops 10 first
Zig ArenaAllocator: 100 bytes allocated, all freed by one deinit
Zig sort.pdq: { 10, 20, 30 }; DynamicBitSet: bit 65 is true, count 1
Rust Vec: len 3, last 20
Rust Vec::swap_remove(0): [250]
Rust BinaryHeap<Reverse>: pops 10 first
Rust BTreeMap: keys in order [10, 20, 30]
C qsort: 10 20 30; bsearch(20) found at index 1
```

Look at the Zig column. Every structure in it is one this book built: with Chapters 14 to 20 behind you, none of `ArrayList` growing by doubling, a `MultiArrayList` as columns with `swapRemove`, a hash map's probing, a heap's sifting, an arena's cursor, a pool's free list or `pdq`'s partitioning is a black box. You know what each costs and where it fails. That is what "a working understanding" means.

## 31.10 What to learn next

This book has two sequels, and they are the two ends of the diagram below. **Book 2, *Reverse Engineering*,** is the second branch: it takes the habits of Chapters 22 and 23 (observe, hypothesize, test, read the manual) and turns them on programs you did not write, with Ghidra as the main tool, Linux first and a native Windows section. **Book 3, *Systems Programming*,** is the first branch and the "operating system step" at the bottom: it builds practical system components with Zig as the main language, and keeps assembly for the few places the hardware requires it (processor start-up, interrupt entry, context-switch stubs). Their outlines are in the repository's `outlines/` directory; both are written (Book 2 has 37 chapters and Book 3 has 36), in the directories `book_002/` and `book_003/` of the same repository.

```text
                        What do you want to be able to do?
                                      |
        +------------------+----------+------------+-------------------+
        |                  |                       |                   |
  write systems code   understand other       make a machine      read big real
  and tools in Zig     people's programs      of your own         programs
        |                  |                       |                   |
  Zig language ref;    a disassembler;        an emulator for a    a real project's
  call assembly (§31.9); a debugger of your     tiny CPU (CHIP-8,    hot loop: lldb,
  port a chapter's     own; ELF/PE parsers    6502); a bytecode    objdump -d, the
  data structure       (Chapters 24, 28)      VM (Chapters 15, 16) compiler's -S output
  to Zig                                                           (Chapter 25)
        |                  |                       |                   |
        +------------------+-----------+-----------+-------------------+
                                       |
          then: a second instruction set (the method of 31.2), then an operating
          system step: a bootloader that loads something (Chapters 27 and 28 stop short of it)
```

Concretely, five projects that this book has prepared you for, and one thing for each that you will have to learn on your own:

1. **A Zig program that calls assembly** (§31.9). Port one of the book's data structures to Zig, and write its hot loop in assembly behind a `callconv(.c)` function. *New:* Zig's build system (`build.zig`), which this book did not need.
2. **A disassembler** for a small instruction set (the AVR's 16-bit instructions are a good size). *New:* nothing, except reading the instruction set manual closely: it is Chapter 23 as a project.
3. **An emulator for a tiny CPU** (CHIP-8, the 6502). Chapter 29 and Chapter 30 used emulators; here you write one. *New:* how real hardware's timing works, if you want it to be faithful.
4. **A bytecode virtual machine**: a stack machine (Chapter 15) with a dispatch loop. *New:* the design of an instruction set (the six questions, asked as a designer).
5. **The next step past Chapter 28**: from UEFI, load a second program from disk and jump to it. *New:* `ExitBootServices` and the file protocols, which Chapter 28 did not build. This is where "a kernel" begins, and it is a large step.

For reading: the primary documents of §31.8 first. Beyond them, these are books and manuals, not blogs: the *Intel Software Developer's Manual* (volumes 1 and 2), the *Zig Language Reference* (ziglang.org/documentation), *The Rust Programming Language* and *The Rustonomicon* (both from the Rust project), and the *System V ABI* for x86-64. The book **owes** you one thing, honestly: it is a *first* language book, and there are subjects it did not do (floating point and SIMD beyond Chapter 16's SSE2, threads and atomics, virtual memory from the kernel's side, a real debugger's internals). Each of those has a primary document, and you now know how to read one.

## 31.11 Guided exercises

1. **A machine from the book's own appendix.** Answer the six questions for **32-bit x86 Linux**, using only Chapter 2's optional `hello32.asm` and Appendix C. (Which instruction enters the kernel? Where does the system call number go? Which registers carry arguments?) Check your answers by assembling `hello32.asm` for the 32-bit target and reading the bytes of the system call instruction.
2. **Decode a word.** Decode `0x0b020000`, the second instruction of `add3.aarch64.s`, field by field, from the layout of §31.7, by hand. Then write a ten-line script that does the same for any `ADD (shifted register)` word, and check that it agrees with `llvm-objdump`.
3. **One instruction changes.** Try to assemble `add3.riscv64.s` for the **32-bit** target (`-triple=riscv32`) and read the error. Then write `add3.riscv32.s`. Predict which instruction changes and why (the *W* suffix means "operate on the low 32 bits of a 64-bit register", and a 32-bit machine has no such thing), what happens to the encoding, and what happens to the size.
4. **Your own assembly function, called from Zig.** Write `max2(a, b)` in assembly for x86-64 System V (no flags tricks needed: `cmp` and `cmovg`), and call it from a Zig program in the manner of `callasm.zig`. Test it on `max2(3, 9)`, `max2(9, 3)` and `max2(-1, -5)`.
5. **Inline assembly to standard error.** Change `ch31_inline.zig` so that it writes to **standard error** (file descriptor 2) and exits with status 3. Check both with a shell redirection.
6. **A layout that changes.** Declare the record `{ u8 a; u16 b; u8 c; u32 d; u8 e }` of Chapter 12's exercise 1 in C, in Rust (once with `#[repr(C)]` and once without) and in Zig (as `extern struct` and as a plain `struct`). Print the sizes. Which ones disagree?

## 31.12 Independent challenge

Take a machine of your own choosing and answer the six questions for it, **from its documentation**, in a short file. The book's answer is for **32-bit ARM Linux** (and a second, short one for **32-bit MIPS Linux**): the system call convention from `man 2 syscall`, the register names and the calling convention from the procedure call standard, the instruction set from its manual; then `add3` and an `exit(7)` program, assembled with `llvm-mc` and `ld.lld`, with the bytes and the disassembly checked against what you predicted. Say plainly which parts you ran and which only assembled. (The files for these two are in this directory: `add3.arm.s`, `exit7.arm.s`, `add3.mips.s` and `exit7.mips.s`; the answer is in the solutions, and it is written the way §31.7 was.)

## 31.13 Broken program

There is no broken program in this chapter. The book's broken programs each had a *bug* that a tool could show you (Chapters 5 to 30); a six-question table has no bug a program can show. Its failures are **wrong answers**, and the way to find them is the one of this chapter: check each answer against the primary document, and then against an experiment. The nearest thing to a broken program is a wrong guess caught by an assembler: try to assemble `add3.riscv64.s` with `-triple=x86_64-linux-gnu`, and read the error.

## 31.14 Documentation exercise

1. In the Arm Architecture Reference Manual, find the entry for `ADD (shifted register)` and read the encoding diagram. What does `imm6` do? What happens if `shift` is `0b11`? Check `llvm-mc --show-encoding` for `add w0, w1, w2, lsl #3` and match every field.
2. In the RISC-V unprivileged specification, find the *W* instructions (`ADDW`) and the sentence that says what they do with the upper 32 bits. How does that explain exercise 3?
3. In the `man 2 syscall` page, find the architecture-specific note for **MIPS**, and say what is different about its error reporting compared with x86-64.

## 31.15 Summary

- Six questions get you started on any machine: the unit of execution and the entry point; the registers; the memory and its map; the input, output and stop; the calling convention; the tools and the manual.
- The same function, `add3`, is 6 bytes on x86-64, 12 on RISC-V and AArch64, 10 on AVR and 12 on 32-bit ARM and MIPS. The sizes come from the design: variable against fixed length, two operands against three, 8 bits against 64.
- Memory maps differ most: x86-64 Linux has virtual memory; UEFI gives a map of physical memory; the AVR has three address spaces; RISC-V `virt` is a physical map with devices at fixed addresses. On a bare machine the map is the first thing to read.
- You can verify a guess about a machine you cannot run by assembling it and checking the encoding against the manual (§31.7). You cannot verify behaviour that way.
- Zig, Rust and C are built on what this book taught: layouts (`extern struct`, `#[repr(C)]`), inline assembly with its four parts, and `extern` functions whose declaration is the contract. The data structures of Chapters 15 to 20 are in Zig's standard library; you know what is inside each.
- Next: a Zig program that calls assembly, a disassembler, an emulator, a bytecode VM, or the step past UEFI. Each has one new thing to learn and the habits to learn it.

## 31.16 Transfer

This whole chapter is the transfer section of the book. One last note on what the *habits* are, since they are what you keep: **ask what the machine really does; answer from the primary document; check by experiment; keep the test that shows you were right; say honestly what you did not check.** That is how the programs, the tables and the numbers in this book were made, and it is how the next ones will be.
