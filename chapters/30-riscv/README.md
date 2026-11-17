# Chapter 30 — RISC-V in QEMU: A Different Instruction Set

**Prerequisites:** Chapters 2 to 9 (registers, memory, flags, loops, functions), Chapter 24 (what a linker does), and, for the debugging section, Chapter 22. Chapter 27 (the BIOS boot sector) is the best preparation: it is the same idea, a program with nothing under it, on a different machine. This is the last of the short **capstone** chapters before the closing one: it gives fewer instructions than the earlier chapters and expects more reading of documentation.

<!-- diagrams: 8 -->

**By the end of this chapter you can:**
- Read and write RV64 assembly: the 32 registers and their ABI names, the six instruction formats, loads and stores, compare-and-branch, `lui`/`auipc`, and the calling convention.
- Say what is different from x86-64 and what is the same, with the evidence: no flags register, no trap on division by zero, fixed-size instructions.
- Write a **linker script** that places a program where a machine expects it, and build a program for QEMU's `virt` machine with `llvm-mc` and `ld.lld`.
- Talk to a **memory-mapped device** (the serial port) by reading and writing its registers, and know that reading a register can change the device.
- Write a command interface on a serial port, a **trap handler**, and a **timer interrupt handler**.
- Debug a program that has no operating system under it, with LLDB attached to QEMU.

The chapter uses QEMU 10.2.1 with OpenSBI v1.8, LLVM 21.1.8, and Zig 0.17.1; the build products and the output below are checked by `make test`. Nothing here was run on a real RISC-V board.

## 30.1 A new instruction set, the same machine

Chapter 27 ran the same program on a PC with no operating system; Chapter 28 did it again on modern firmware; Chapter 29 on a microcontroller. This chapter is the same exercise on a processor whose design is **open**: **RISC-V**. Its instruction set is published by an international non-profit and anyone may build a chip from it. It is used in microcontrollers and in boards that run Linux, and it is the cleanest modern example of a **load/store RISC** (reduced instruction set computer) design to read.

I use **RV64IMA**: the 64-bit base integer instructions (`I`), multiply and divide (`M`), and atomic memory operations (`A`). QEMU's `virt` machine has far more (floating point, compressed instructions, vector); the programs here do not need it. The book's tools do the work: `llvm-mc` assembles with `-triple=riscv64 -mattr=+m,+a`, `ld.lld` links, and `qemu-system-riscv64 -machine virt` runs the result.

What you will notice, compared with the x86-64 of the rest of the book:

| | x86-64 | RISC-V (RV64) |
|---|---|---|
| Instruction size | 1 to 15 bytes | **4 bytes** (2 with the optional compressed extension) |
| Registers | 16 general, with special roles | 32 general: `x0` is always zero, the rest are alike |
| Flags | `ZF`, `CF`, `SF`, `OF`... set by most instructions | **none**: a branch compares two registers itself |
| Memory operands | most instructions can read or write memory | only `load` and `store` instructions touch memory |
| Addressing | `[base + index*scale + disp]` | `offset(base)`: a 12-bit offset and one register |
| Divide by zero | an exception (Chapter 4's `SIGFPE`) | a defined result, no exception (§30.11) |
| Calling convention | System V: `rdi`, `rsi`, ... | `a0`...`a7`; `ra` holds the return address |

> **Look it up.** The instruction set is defined by two documents from RISC-V International: the *Unprivileged ISA* specification (instructions and registers) and the *Privileged ISA* specification (machine modes, traps, the control registers), both at [riscv.org/technical/specifications](https://riscv.org/technical/specifications/). The calling convention is in the RISC-V ELF psABI document, [riscv-elf-psabi-doc](https://github.com/riscv-non-isa/riscv-elf-psabi-doc/blob/master/riscv-cc.adoc). LLVM's notes on what it supports are in [RISCVUsage](https://llvm.org/docs/RISCVUsage.html). This chapter quotes none of them; it points you to the page where each fact lives.

## 30.2 Registers, formats, and the calling convention

There are 32 integer registers, `x0` to `x31`, each 64 bits wide in RV64. Assemblers accept both the numbers and the **ABI names**, which say what the calling convention uses each for:

```text
 +-----+-------+-----------------------+  +-----+-------+-----------------------+
 | x0  | zero  | always 0              |  | x16 | a6    | argument 6            |
 | x1  | ra    | return address        |  | x17 | a7    | argument 7 (system call / SBI number)|
 | x2  | sp    | stack pointer         |  | x18 | s2    | saved                 |
 | x3  | gp    | global pointer        |  | x19 | s3    | saved                 |
 | x4  | tp    | thread pointer        |  | x20 | s4    | saved                 |
 | x5  | t0    | temporary             |  | x21 | s5    | saved                 |
 | x6  | t1    | temporary             |  | x22 | s6    | saved                 |
 | x7  | t2    | temporary             |  | x23 | s7    | saved                 |
 | x8  | s0/fp | saved / frame pointer |  | x24 | s8    | saved                 |
 | x9  | s1    | saved                 |  | x25 | s9    | saved                 |
 | x10 | a0    | argument 0 / result   |  | x26 | s10   | saved                 |
 | x11 | a1    | argument 1 / result   |  | x27 | s11   | saved                 |
 | x12 | a2    | argument 2            |  | x28 | t3    | temporary             |
 | x13 | a3    | argument 3            |  | x29 | t4    | temporary             |
 | x14 | a4    | argument 4            |  | x30 | t5    | temporary             |
 | x15 | a5    | argument 5            |  | x31 | t6    | temporary             |
 +-----+-------+-----------------------+  +-----+-------+-----------------------+
```

`x0` reads as zero and ignores writes, which removes a number of instructions: `mv a0, a1` is `addi a0, a1, 0`; `ret` is `jalr x0, 0(ra)`; `li a0, 5` is `addi a0, x0, 5`; a plain jump `j label` is `jal x0, label`: the return address goes nowhere. The **calling convention** is simple: arguments in `a0` to `a7`, results in `a0` and `a1`; **`s0` to `s11` and `sp` must be preserved**, everything else (`t0`-`t6`, `a0`-`a7`, `ra`) may be changed; the stack stays 16-byte aligned. Compare Chapter 9's System V list: the same idea, with every callee-saved register listed up front.

### Six formats

Every instruction is one 32-bit word, and there are only six layouts. The register fields are always in the same places, which makes the hardware simple:

```text
 bit  31          25 24   20 19   15 14  12 11          7 6        0
 R   | funct7      | rs2   | rs1   | funct3 | rd          | opcode   |  add, sub, and, mul ...
 I   | imm[11:0]           | rs1   | funct3 | rd          | opcode   |  addi, loads, jalr
 S   | imm[11:5]   | rs2   | rs1   | funct3 | imm[4:0]    | opcode   |  stores
 B   | imm[12|10:5]| rs2   | rs1   | funct3 | imm[4:1|11] | opcode   |  conditional branches
 U   | imm[31:12]                          | rd          | opcode   |  lui, auipc
 J   | imm[20|10:1|11|19:12]               | rd          | opcode   |  jal
```

<!-- expect: make -s encodings => 00c58533 -->
`make encodings` assembles one instruction of each format (`encodings.S`) and shows the machine words:

<!-- run: make -s encodings -->
```console
$ make encodings
Disassembly of section .text:

0000000000000000 <r_type>:
       0: 00c58533     	add	a0, a1, a2

0000000000000004 <i_type>:
       4: ffb58513     	addi	a0, a1, -0x5

0000000000000008 <s_type>:
       8: 00a13823     	sd	a0, 0x10(sp)

000000000000000c <b_type>:
       c: feb50ae3     	beq	a0, a1, 0x0 <r_type>

0000000000000010 <u_type>:
      10: 12345537     	lui	a0, 0x12345

0000000000000014 <j_type>:
      14: fedff0ef     	jal	0x0 <r_type>
```

Take the first, `add a0, a1, a2` = `0x00c58533`, and cut it by the table:

```text
 0x00c58533 = | 0000000 | 01100 | 01011 | 000 | 01010 | 0110011 |
              | funct7  | rs2   | rs1   | f3  | rd    | opcode  |
              |    0    | 12    | 11    |  0  | 10    | 0x33    |  = add a0, a1, a2
```

`check_riscv.py` does this cutting in code for four of the six words. The odd one is the **branch**: its offset, a multiple of two, is stored in scrambled pieces (`imm[12|10:5]` and `imm[4:1|11]`), so that the sign bit is always bit 31 and the register fields stay where they are. `beq a0, a1, r_type` at address 12 jumps back 12 bytes; the assembler computed `-12` and spread it over four fields (`feb50ae3`). You will not decode these by hand again; the point is that the layout is regular and small.

### Constants and addresses

An instruction has room for a 12-bit immediate (-2048 to 2047), so a 32-bit constant takes two instructions: `lui` sets the top 20 bits, and `addi` adds the low 12. There is a trap: `addi` **sign-extends** its immediate, so if bit 11 of the low part is set, the high part must be one larger. `0x12345678` is `lui 0x12345` + `addi 0x678`; `0x12345fff` is not `lui 0x12345` + `addi 0xfff`:

<!-- expect: printf 'li a0, 0x12345fff\n' | llvm-mc -triple=riscv64 -filetype=obj -o - | llvm-objdump -d - | tail -n 2 => 0x12346 -->
<!-- run: printf 'li a0, 0x12345fff\n' | llvm-mc -triple=riscv64 -filetype=obj -o - | llvm-objdump -d - | tail -n 2 -->
```console
$ printf 'li a0, 0x12345fff\n' | llvm-mc -triple=riscv64 -filetype=obj -o - | llvm-objdump -d - | tail -n 2
       0: 12346537     	lui	a0, 0x12346
       4: fff50513     	addi	a0, a0, -0x1
```

`lui a0, 0x12346` then `addi a0, a0, -1`: `0x12346000 - 1`. The assembler's `li` does this for you. **Addresses** are made the same way, but relative to the program counter: `auipc rd, imm` ("add upper immediate to PC") puts `pc + (imm << 12)` in `rd`, and a following `addi` or load adds the low 12 bits. The pseudo-instruction `la a0, label` is `auipc` + `addi`; `call label` is `auipc ra, ...` + `jalr`. We use `la` throughout: it works wherever the program is placed. (§30.18 shows what happens when a compiler's default is not this.)

## 30.3 The machine QEMU gives us

`qemu-system-riscv64 -machine virt` is not a real board. It is a made-up machine designed to be simple for software to drive, and that is why it is the standard way to learn. QEMU can print its own description, in the format firmware hands to an operating system (a *device tree*); `dtb.py` reads it and lists the devices:

<!-- run: make -s map -->
```console
$ make map
0x0000100000      0x1000  test@100000
0x0000101000      0x1000  rtc@101000
0x0002000000     0x10000  clint@2000000
0x000c000000    0x600000  plic@c000000
0x0010000000       0x100  serial@10000000
0x0010100000        0x18  fw-cfg@10100000
0x0020000000   0x2000000  flash@20000000
0x0030000000  0x10000000  pci@30000000
0x0080000000   0x8000000  memory@80000000
```

Here is the same thing as a picture, with the five addresses this chapter uses marked:

```text
 0x0000_0000 +--------------------------+
             | (nothing)                |
 0x0000_1000 | boot ROM: finds the hart number and device tree, jumps to RAM
 0x0010_0000 | test finisher            |  <- write 0x5555 here and QEMU exits (we use it to stop)
 0x0010_1000 | real-time clock          |
 0x0200_0000 | CLINT (timer)            |  <- mtimecmp at +0x4000, mtime at +0xBFF8
 0x0C00_0000 | PLIC (interrupt routing) |
 0x1000_0000 | UART 0 (the serial port) |  <- our output and input
 0x2000_0000 | flash (firmware images)  |
 0x3000_0000 | PCI bus window           |
 0x8000_0000 +--------------------------+  <- RAM: 128 MiB by default
             | our program, then its stack
 0x8800_0000 +--------------------------+
```

A **hart** (hardware thread) is the RISC-V word for what x86 calls a core or a logical processor. The machine has one by default, hart 0. There is no I/O instruction (no `in`/`out`): every device is a block of addresses, and a load or store to one is a request to the device. This is **memory-mapped I/O**.

### Who runs first

```text
   power on ---> QEMU's boot ROM (0x1000) ---> next stage, at 0x80000000
                                                  |
                      -bios none                  |                -bios default (OpenSBI)
        +-----------------------------+           |        +-----------------------------------+
        | your program, machine mode  |<----------+------->| OpenSBI, machine mode, at 0x80000000 |
        | at 0x80000000               |                    |  starts your kernel at 0x80200000   |
        | the highest privilege       |                    |  in supervisor mode; answers ecall  |
        +-----------------------------+                    +-----------------------------------+
```

RISC-V processors have **privilege levels**: *machine* mode (M), the highest, which the firmware uses; *supervisor* mode (S), where an operating system kernel runs; and *user* mode (U), where programs run. We can see the ROM's code with the debugger (§30.10); it ends by jumping to `0x80000000`. QEMU loads whatever you give it with `-kernel` into RAM and, by default, loads the firmware **OpenSBI** at `0x80000000` and starts your kernel after it, at `0x80200000`, in supervisor mode. With `-bios none` there is no firmware: QEMU puts **your** file at its link address in RAM, and the ROM's jump lands in it, in machine mode. I use `-bios none` for most of the chapter, because then nothing is between you and the machine, and `-bios default` for one program in §30.6.

> **Look it up.** QEMU's page for the machine, [RISC-V virt board](https://www.qemu.org/docs/master/system/riscv/virt.html), lists the devices and says what `-bios` and `-kernel` do. The memory map is in QEMU's source, `hw/riscv/virt.c`. The firmware's side is the SBI specification, [riscv-sbi-doc](https://github.com/riscv-non-isa/riscv-sbi-doc), and the OpenSBI project's documentation.

## 30.4 The linker script

There is no loader here (Chapter 24's `ld` made a Linux program that the kernel loaded wherever the file said). We have to say, in a **linker script**, where each section goes in the machine's memory. `virt.ld` is the whole script for this chapter:

<!-- listing: virt.ld -->
```text
/* virt.ld - where the program lives on QEMU's "virt" machine. RAM starts at 0x80000000. QEMU's -kernel option reads this
   ELF file and puts each segment at the address the linker gave it, so this script is the program's memory map. */
OUTPUT_ARCH(riscv)
ENTRY(_start)
MEMORY
{
    ram (rwx) : ORIGIN = 0x80000000, LENGTH = 128M
}
SECTIONS
{
    .text   : { *(.text.start) *(.text .text.*) } > ram
    .rodata : { *(.rodata .rodata.*) } > ram
    .data   : { *(.data .data.*) } > ram
    .bss    : { __bss_start = .; *(.bss .bss.*) *(COMMON) __bss_end = .; } > ram
    . = ALIGN(16);
    . += 4096;                     /* a 4 KiB stack above the program */
    __stack_top = .;
}
```

Read it from the top. `ENTRY(_start)` names the first instruction. `MEMORY` declares one region, RAM, at the address QEMU uses. `SECTIONS` says which input sections go where: code first (the `.text.start` section, which holds `_start`, comes before everything else so that the first byte of RAM is the first instruction), then read-only data, data, and zeroed data. The last lines leave 4 KiB of space and define `__stack_top` there: the program sets `sp` to it, because **nobody gives a bare-metal program a stack**. The symbol is used in assembly as `la sp, __stack_top`.

Link and run with, for example, `ld.lld -T virt.ld -o hello.elf hello.o` and `qemu-system-riscv64 -machine virt -bios none -kernel hello.elf`. QEMU reads the ELF file's program headers and puts each segment at its address: that is the loader.

> **Look it up.** The GNU linker manual's chapter *Linker Scripts*, which `ld.lld` follows (LLD implements most of its commands). You will use four commands: `ENTRY`, `MEMORY`, `SECTIONS`, and the location counter `.`.

## 30.5 The smallest program

File: [`hello.S`](hello.S). It prints a line on the serial port, then switches the machine off:

<!-- listing: hello.S -->
```asm
# hello.S - Chapter 30: the smallest program for QEMU's RISC-V "virt" machine. No operating system, no firmware.
# Prints a line on the first serial port (an NS16550 UART at 0x10000000), then powers the machine off.
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top          # nobody gave us a stack
        la      a0, message
        call    puts
        li      t0, 0x100000             # the "test finisher" device: writing 0x5555 powers the machine off
        li      t1, 0x5555
        sw      t1, 0(t0)
1:      j       1b                       # (never reached under QEMU)

# puts(a0 = address of a zero-terminated string)
puts:
        li      t0, 0x10000000           # UART base
1:      lbu     t1, 0(a0)
        beqz    t1, 3f
2:      lbu     t2, 5(t0)                # line status register
        andi    t2, t2, 0x20             # THRE: transmitter holding register empty
        beqz    t2, 2b
        sb      t1, 0(t0)
        addi    a0, a0, 1
        j       1b
3:      ret

        .section .rodata
message: .asciz "Hello from RISC-V!\n"
```

The serial port is an **NS16550** UART, the same chip family PCs had for decades. QEMU puts it at `0x10000000`, and we use two of its registers:

```text
 +--------+-------------+--------------------------------------------------------------------+
 | offset | register    | what we use                                                        |
 +--------+-------------+--------------------------------------------------------------------+
 | +0     | data        | write: send this byte.  read: take the next received byte         |
 | +1..4  | interrupt enable, FIFO control, line control, modem control: not needed here     |
 | +5     | line status | bit 0 DR: a received byte is waiting                               |
 |        |             | bit 5 THRE: the transmitter can take another byte                  |
 |        |             | bit 6 TEMT: the transmitter is completely idle                     |
 | +6     | modem status: not needed here                                                    |
 +--------+-------------+--------------------------------------------------------------------+
```

`puts` waits until `THRE` is set (`lbu t2, 5(t0)` reads the status; `andi t2, t2, 0x20` keeps bit 5; `beqz` loops), then stores the byte. This is **polling**: the program asks the device over and over. A real UART needs its speed set first; QEMU's does not care. After the last byte the program stores `0x5555` in the **test finisher** and QEMU exits with status 0; that is how a program with no operating system says "I am done". `1: j 1b` is a jump to itself, in case the store did nothing (on real hardware there would be no such device).

<!-- expect: make -s run-hello => Hello from RISC-V! -->
<!-- run: make -s run-hello -->
```console
$ make run-hello
Hello from RISC-V!
```

Look at what the assembler made of `la sp, __stack_top`:

<!-- expect: llvm-objdump -d --no-show-raw-insn hello.elf | grep -A2 "<_start>:" => sp, sp, 0x70 -->
<!-- run: llvm-objdump -d --no-show-raw-insn hello.elf | grep -A2 "<_start>:" -->
```console
$ llvm-objdump -d hello.elf
0000000080000000 <_start>:
80000000:      	auipc	sp, 0x1
80000004:      	addi	sp, sp, 0x70
```

Two instructions: `auipc` and `addi`, as promised. <!-- expect: llvm-size hello.elf | awk 'NR==2 {print $1}' => 104 -->
The whole program is 104 bytes of instructions and data (`llvm-size hello.elf`): every instruction is 4 bytes, and the message with its newline and final zero byte is the last 20 bytes.

> **Look it up.** Which instruction is `ret`? Look in the RISC-V Assembly Programmer's Manual ([riscv-asm-manual](https://github.com/riscv-non-isa/riscv-asm-manual)), which lists the pseudo-instructions: it is `jalr x0, 0(x1)`. And `call`, `la`, `li`, `mv`, `j`, `beqz`? Write each in terms of the real instructions, and check with `llvm-objdump -d` on your own object file.

## 30.6 The same greeting through the firmware

[`hello_sbi.S`](hello_sbi.S) never touches the UART. It asks the firmware to print, and then to shut down, using the **SBI**, the *Supervisor Binary Interface*: the way a supervisor-mode program calls the firmware, with the `ecall` instruction ("environment call"), the number of the service in `a7` and the arguments in `a0`...`a5`. (Chapter 2's `syscall` is the same idea: a program asking the next level up.) Link it with `sbi.ld` (the same script with RAM at `0x80200000`, where OpenSBI hands over) and run it with `-bios default`:

<!-- listing: hello_sbi.S -->
```asm
# hello_sbi.S - the same greeting, but asking the firmware (OpenSBI) to print: no UART code at all.
# QEMU's default firmware, OpenSBI, runs in machine mode and starts this in supervisor mode at 0x80200000
# with a0 = hart (CPU) number and a1 = address of the device tree.
        .globl  _start
        .section .text.start
_start:
        la      s0, message
1:      lbu     a0, 0(s0)
        beqz    a0, 2f
        li      a7, 1                    # SBI legacy extension 0x01: console putchar(a0)
        ecall
        addi    s0, s0, 1
        j       1b
2:      li      a7, 0x53525354           # SBI "SRST" extension: system reset
        li      a6, 0                    # function 0: system_reset
        li      a0, 0                    # type 0: shutdown
        li      a1, 0                    # reason 0: none
        ecall
3:      j       3b
        .section .rodata
message: .asciz "Hello from supervisor mode, by SBI!\n"
```

OpenSBI prints a banner first (it is long: the platform, the devices, the privilege features), and our line comes after it. The banner depends on the firmware version, so only the last line is shown:

<!-- expect: make -s run-sbi | tail -n 1 => Hello from supervisor mode, by SBI! -->
<!-- run: make -s run-sbi | tail -n 1 -->
```console
$ make run-sbi | tail -n 1
Hello from supervisor mode, by SBI!
```

Two things are worth seeing. The service numbers are readable: `0x53525354` is the ASCII text `SRST`, the "system reset" extension (`0x4442434E` is `DBCN`, the newer debug-console extension, which is what a new program should use; extension `0x01`, the *legacy* console, is deprecated but OpenSBI v1.8 still provides it). And **a supervisor-mode program cannot do everything machine mode can**: the control registers whose names begin with `m` (such as `mhartid`) are machine-mode only, and the Privileged specification says that touching one from supervisor mode raises an illegal-instruction exception. (I did not run that. OpenSBI's banner, which `make run-sbi` prints, lists the address ranges it lets supervisor mode use: the UART and the test finisher are among them.) The firmware exists to hold that line.

## 30.7 Functions and the stack frame

[`frames.S`](frames.S) has two functions that show the calling convention. `square` calls nobody, so it needs nothing from the stack and does not touch `ra`:

<!-- listing: frames.S:29-32 -->
```asm
# square(a0 = n) -> a0 = n * n
square:
        mul     a0, a0, a0
        ret
```

`fact` calls itself. A call overwrites `ra`, so it must save its own return address first, and it keeps `n` in `s0` across the call, so it must save the caller's `s0` and give it back:

<!-- listing: frames.S:34-50 -->
```asm
# fact(a0 = n) -> a0 = n!   (n = 0 and 1 give 1)
fact:
        addi    sp, sp, -16              # a 16-byte frame: the stack pointer stays 16-byte aligned
        sd      ra, 8(sp)                # where we return to
        sd      s0, 0(sp)                # s0 is callee-saved: we promise to give it back unchanged
        mv      s0, a0                   # keep n across the recursive call
        li      t0, 1
        ble     a0, t0, 1f
        addi    a0, a0, -1
        call    fact                     # a0 = (n-1)!
        mul     a0, a0, s0               # n * (n-1)!
        j       2f
1:      li      a0, 1
2:      ld      ra, 8(sp)
        ld      s0, 0(sp)
        addi    sp, sp, 16
        ret
```

Here is the stack while `fact(3)` is two calls deep; `sp` is lowest, the stack grows toward lower addresses:

```text
 high addresses
              +---------------------+
              | caller's frame      |
 fact(3)  --> +---------------------+
              | ra  (return into _start)   | 8(sp)
              | s0  (the caller's s0)      | 0(sp)        n = 3 lives in s0 now
 fact(2)  --> +---------------------+
              | ra  (return into fact(3))  |
              | s0  (3: fact(3)'s n)       |              n = 2 lives in s0 now
 fact(1)  --> +---------------------+
              | ra  (return into fact(2))  |
              | s0  (2)                    |   <- sp   fact(1) stops here: n <= 1 gives 1
              +---------------------+
 low addresses
```

Every frame is 16 bytes (`addi sp, sp, -16`) so that `sp` stays 16-byte aligned, as the ABI requires. `ld ra, 8(sp)` and `ret` unwind it. Run it:

<!-- run: make -s run-frames -->
```console
$ make run-frames
square(12) = 144
fact(10) = 3628800
```

The mistake that goes with this is easy to make and hard to see, because nothing crashes: forget to save `ra`. The broken program for this chapter is exactly that (§30.15).

## 30.8 The program: OSE modifiers over the serial port

[`cmd.S`](cmd.S) is the chapter's main program: a prompt, a line editor, and five commands, in <!-- expect: wc -l < cmd.S => 166 -->166 lines plus [`serial.inc`](serial.inc), the library of the helper functions (`put_char`, `get_char`, `puts`, `read_line`, `match`, `parse_dec`, `parse_hex`, `print_dec`, `print_hex`), each with its contract in a comment. The commands:

```text
   help           list the commands
   mod N          the OSE ability modifier of a score, by the Chapter 5 rule (3-8: -1, 9-12: 0, 13-18: +1)
   peek ADDR      read the byte at a hexadecimal address: RAM, or a device register
   time           read the machine's clock
   quit           power the machine off
```

The main loop reads a line and tries each command word in turn with `match`, which returns the rest of the line (after the word and its spaces) or 0:

<!-- listing: cmd.S:31-42 -->
```asm
        mv      a0, s0
        la      a1, w_help
        call    match
        bnez    a0, cmd_help
        mv      a0, s0
        la      a1, w_mod
        call    match
        bnez    a0, cmd_mod
        mv      a0, s0
        la      a1, w_peek
        call    match
        bnez    a0, cmd_peek
```

The dispatch is a chain of tests because that is the simplest thing that works. A table of (word, handler) pairs would be the next step. Here is a session (the lines after `>` were typed, and `read_line` echoes them, because a raw serial port does not):

<!-- run: make -s run-cmd < cmd.in -->
```console
$ make run-cmd < cmd.in
OSE on RISC-V. Type help.
> help
Commands: help, mod N, peek ADDR, time, quit
> mod 12
Modifier: 0
> mod 2
Score must be 3 to 18.
> mod 18
Modifier: +1
> mod x
Score must be 3 to 18.
> peek 80000000
0x17
> peek 99999999999
Fault: mcause=5 at 0x8000018c, address 0x0000099999999999
> foo
Unknown command. Type help.
> quit
Bye.
```

Four things in it deserve a comment.

**The modifier rule is the same, with different edges.** `mod x` is refused because `parse_dec` accepts only a whole number: it requires that the text **ends** after the digits (a `0` byte), that there is at least one digit, and that there are at most 18 (so the value fits in 64 bits). `check_riscv.py` tries the edges: 3, 8, 9, 12, 13, 18, 19, 0, -1, twenty digits, and `007`.

**`peek` reads memory.** `peek 80000000` printed `0x17`: the first byte of the program itself. That is the low byte of the `auipc` instruction at the start of `_start` (the opcode `0x17`, for `rd = sp`). You are reading your own code.

**`peek` can fail, and then the processor does something.** `peek 99999999999` asked for an address where nothing exists, and the `lbu` raised an **exception**. The processor stopped what it was doing and jumped to the address in the register `mtvec`, which `_start` set to `trap`. Look at the handler:

<!-- listing: cmd.S:122-142 -->
```asm
trap:
        la      sp, __stack_top
        la      a0, m_fault
        call    puts
        csrr    a0, mcause
        call    print_dec
        la      a0, m_at
        call    puts
        csrr    a0, mepc
        li      a1, 8
        call    print_hex
        la      a0, m_addr
        call    puts
        csrr    a0, mtval
        li      a1, 16
        call    print_hex
        li      a0, 10
        call    put_char
        la      t0, main_loop            # do not return to the failed instruction: restart at the prompt
        csrw    mepc, t0
        mret
```

Three control registers tell the story: `mcause` says why (5 is *load access fault*, which is what a read of a nonexistent address gives; the Privileged specification lists every cause), `mepc` is the address of the instruction that failed (it is the `lbu` in `cmd_peek`; `check_riscv.py` finds it in the disassembly), and `mtval` is the bad address. The handler prints them and does **not** return to the failed instruction (it would fail again): it writes the address of `main_loop` into `mepc` and executes `mret`, which jumps to `mepc` and returns to the privilege level saved in `mstatus`. The program goes back to the prompt and carries on.

**Reading a device register is not always harmless.** Reading memory does nothing to memory; reading a device can. The UART's data register, at offset 0, is the next received byte, and reading it *takes the byte out of the device*:

<!-- expect: printf 'peek 10000000\nhelp\nquit\n' | make -s run-cmd => > elp -->
<!-- run: printf 'peek 10000000\nhelp\nquit\n' | make -s run-cmd -->
```console
$ printf 'peek 10000000\nhelp\nquit\n' | make -s run-cmd
OSE on RISC-V. Type help.
> peek 10000000
0x68
> elp
Unknown command. Type help.
> quit
Bye.
```

The `peek` consumed the `h` of the next line (`0x68`, the ASCII code of `h`), so the next command was `elp`. The status register, at offset 5, is safe to read: with nothing waiting it is `0x60` (bits 5 and 6), and with a byte waiting it is `0x61`. Hardware manuals say, for each register, whether a read has an effect. Reading them is how you know.

`time` reads the CLINT's `mtime` register at `0x0200BFF8`, a 64-bit counter that increases 10,000,000 times a second. Its value depends on how long the machine has run, so it is not in the transcript above; the test checks that two readings increase.

## 30.9 Optional: a timer interrupt

An **interrupt** is an exception that comes from outside the program: a device wants attention. [`tick.S`](tick.S) uses the machine timer. The clock `mtime` counts; when it reaches the value in `mtimecmp`, the processor (if interrupts are enabled) stops, saves where it was in `mepc`, and jumps to `mtvec`, with the top bit of `mcause` set to say "interrupt" and the number 7 for "machine timer". The handler counts one tick, writes a new deadline 0.1 s later, and returns; the main program sleeps with `wfi` ("wait for interrupt") and prints a line when the counter changes:

```text
  mtime  |   deadline 1        deadline 2        deadline 3
  count  |       |                 |                 |
   ^     |       v                 v                 v
   |     |      /|                /|                /|        mtime climbs at 10 MHz
   |     |    /  |              /  |              /  |
   |     |  /    |            /    |            /    |
   |     |/      |          /      |          /      |
   +-----+-------+---------+-------+---------+-------+-----> time
         start   0.1 s    handler   0.2 s    handler   0.3 s
                          runs,                runs,
                          sets the             sets the
                          next deadline        next
```

The handler has a subtle problem: it runs *at any moment*, between any two instructions of the main program, so it must leave every register exactly as it found it. It cannot push registers on the stack to make room, because it does not know whether `sp` is valid. RISC-V's answer is `mscratch`, a control register that belongs to the handler. The first line swaps `t0` with it, so `t0` now holds a pointer to a save area:

<!-- listing: tick.S:49-68 -->
```asm
trap:
        csrrw   t0, mscratch, t0         # t0 = &save, mscratch = the interrupted t0
        sd      t1, 0(t0)
        sd      t2, 8(t0)
        csrr    t1, mcause
        bgez    t1, 9f                   # top bit clear: an exception, not an interrupt: we do not expect one
        li      t2, MTIME
        ld      t1, 0(t2)
        li      t2, INTERVAL
        add     t1, t1, t2
        li      t2, MTIMECMP
        sd      t1, 0(t2)                # next deadline (this also clears the pending interrupt)
        la      t2, ticks
        ld      t1, 0(t2)
        addi    t1, t1, 1
        sd      t1, 0(t2)
        ld      t1, 0(t0)
        ld      t2, 8(t0)
        csrrw   t0, mscratch, t0         # t0 = the interrupted t0 again, mscratch = &save again
        mret
```

`csrrw t0, mscratch, t0` ("CSR read and write") exchanges the two in one step. The handler then saves `t1` and `t2`, does its work, restores them, and swaps back. Interrupts are enabled in two places, the *global* switch `MIE` (bit 3 of `mstatus`) and the *per-source* switch `MTIE` (bit 7 of `mie`); the program sets both. The output, with three ticks 0.1 s apart (the test measures that the run took at least 0.3 s):

<!-- expect: make -s run-tick => tick 3 -->
<!-- run: make -s run-tick -->
```console
$ make run-tick
tick 1
tick 2
tick 3
```


## 30.10 Debugging with nothing under the program

QEMU can wait, stopped, before it runs the first instruction, with a **gdb stub** (a server that speaks the protocol GDB defined, `-S -gdb tcp::12345`), and LLDB can attach to it. [`debug.sh`](debug.sh) starts QEMU that way and runs the commands in [`debug.lldb`](debug.lldb). (This machine's GDB was built for x86 only; LLDB, built with the LLVM RISC-V backend, understands RISC-V.) The session starts at the very first instruction QEMU runs, the boot ROM:

<!-- expect: ./debug.sh => 0x1000: auipc  t0, 0x0 -->
<!-- run: ./debug.sh | sed -n '/disassemble -c 6/,/breakpoint set/p' -->
```console
$ ./debug.sh        # (the disassemble step of the session)
(lldb) disassemble -c 6
->  0x1000: auipc  t0, 0x0
    0x1004: addi   a2, t0, 0x28
    0x1008: csrr   a0, mhartid
    0x100c: ld     a1, 0x20(t0)
    0x1010: ld     t0, 0x18(t0)
    0x1014: jr     t0
(lldb) breakpoint set -n puts
```

That is the ROM of §30.3: it finds the hart number (`csrr a0, mhartid`), loads the address of the device tree into `a1` and the next stage's address into `t0` (two loads from its own data), and jumps there (`jr t0`). Then the session sets a breakpoint on `puts`, runs to it, and looks at the registers:

<!-- run: ./debug.sh | sed -n '/x\/s \$a0/,/stepi/p' -->
```console
$ ./debug.sh        # (a0 at the breakpoint)
(lldb) x/s $a0
0x80000054: "Hello from RISC-V!\n"
(lldb) stepi
```

`a0` is the address of the message, and `x/s $a0` reads the string. Three `stepi`s later `t1` holds `0x48`, the letter `H`. The tools of Chapter 22 all work: breakpoints, registers, stepping, disassembly, memory. What does not exist is anything to catch your mistakes: a bad address is not a signal and a message from the kernel, it is a trap into whatever `mtvec` points to, which is nothing unless you wrote it.

## 30.11 Compared with x86-64

**Compare-and-branch, no flags.** The same C function, compiled by clang 21.1.8 for both machines (`make compare` regenerates the files in `languages/`, `check_riscv.py` checks they are current):

<!-- listing: languages/mod.c:4-8 -->
```c
int modifier(int score) {
    if (score < 9) return -1;
    if (score < 13) return 0;
    return 1;
}
```

RISC-V (`-O1`): six instructions, no branch at all.

<!-- listing: languages/mod.rv64.s:8-15 -->
```asm
modifier:                               # @modifier
# %bb.0:
	slti	a1, a0, 9
	slti	a0, a0, 13
	xori	a0, a0, 1
	neg	a1, a1
	or	a0, a1, a0
	ret
```

x86-64 (`-O1`, Intel syntax):

<!-- listing: languages/mod.x86_64.s:7-18 -->
```asm
modifier:                               # @modifier
# %bb.0:
	push	rbp
	mov	rbp, rsp
	xor	ecx, ecx
	cmp	edi, 13
	setge	cl
	cmp	edi, 9
	mov	eax, -1
	cmovge	eax, ecx
	pop	rbp
	ret
```

`slti a1, a0, 9` sets `a1` to 1 if `a0 < 9` and to 0 otherwise: **set if less than**, the RISC-V way to get a comparison result into a register, since there are no flags to hold it. The compiler combines three of these to build -1, 0, or 1. The x86 version compares and uses `setge` and `cmovge`; it also builds a frame with `push rbp` (this compiler's default on x86), where the leaf function on RISC-V needs nothing.

**Dividing by zero.** On x86-64 `div` and `idiv` raise an exception (the `SIGFPE` of Chapter 4's broken program). RISC-V defines the result instead: `x / 0` is all ones (-1), `x % 0` is `x`, and the one overflow, the most negative number divided by -1, gives that number back. [`div0.S`](div0.S):

<!-- expect: make -s run-div0 => 7 / 0 = -1, 7 % 0 = 7 -->
<!-- run: make -s run-div0 -->
```console
$ make run-div0
7 / 0 = -1, 7 % 0 = 7, top bit of (-2^63) / -1 = 1
```

This is a design decision with a cost: **errors that trap are noticed; errors that return a number are not**. A calculator written for RISC-V must test for a zero divisor itself (the independent challenge does).

**Instruction size.** Every instruction is 4 bytes, so `la` is two of them and a 64-bit constant can be five. The optional *compressed* extension (`C`) gives common instructions a 16-bit form. The same program assembled both ways:

<!-- expect: make -s size => 1698 bytes of code and constants in cmd.o -->
<!-- run: make -s size -->
```console
$ make size
cmd.S without and with the C extension:
1698 bytes of code and constants in cmd.o
1420 bytes of code and constants in cmd_c.o
```

The compressed build is smaller (the `.text` and `.rodata` together). The chapter's programs use the plain 4-byte forms because they are easier to read in a disassembly: the instruction at address *a* is followed by the one at *a* + 4.

**XLEN.** The register width is a parameter of the ISA: RV32 has 32-bit registers, RV64 has 64-bit ones, and the same C `long long` multiply is one `mul` on RV64 and six instructions with `mulhu` on RV32 (exercise 6).

## 30.12 What this is not

QEMU's `virt` is a designed-for-teaching machine; real boards have their own memory maps, their own UARTs, and their own firmware, and a program written for `virt` will not run on one without changes. I did not run any of this on hardware. Missing from the chapter, besides everything an operating system provides: more than one hart (the others would have to be started through the SBI), memory protection and virtual memory (the page-table machinery of supervisor mode), the PLIC (routing device interrupts), floating point, and the optional extensions that make RISC-V fast.

## 30.13 Guided exercises

Solutions are in `exercises/solutions/ch30/` (`python3 -I check_ch30.py` builds and runs them all on QEMU). Programs assemble with `llvm-mc -filetype=obj -triple=riscv64 -mattr=+m,+a -g -I . FILE.S` and link with `ld.lld -T virt.ld`; the helpers are in `serial.inc`.

1. **A different greeting.** Change `hello.S` to print its message **three times** with a loop (`s0` counts; it is callee-saved, so `puts` keeps it). What does the program do if you use `t0` as the counter instead? Why?
2. **Case flip.** Write a program that reads a line (use `read_line`) and prints it with the case of every letter flipped, until it reads `quit`. The two cases of an ASCII letter differ in one bit.
3. **Two readings of the clock.** Read `mtime`, run a loop of *N* passes, read it again, and print the difference. How long does a pass take? Try *N* = 1,000 and 2,000,000 (assemble with `--defsym N=...`).
4. **A checksum.** Print the sum of the bytes of the string `Hello`, and that sum reduced to one byte.
5. **A command.** Add `sum A B` to `cmd.S`: two whole numbers, their sum. `parse_dec` insists that the whole text is one number, so you must split the line. What does `sum 5` print?
6. **RV32.** Compile `long long mul64(long long a, long long b) { return a * b; }` for `--target=riscv32 -march=rv32im` and for `--target=riscv64 -march=rv64im`. Explain the difference.

## 30.14 Independent challenge

Write a **calculator** for the serial port. A line is `NUMBER OPERATOR NUMBER` (the operator one of `+ - * / %`, the numbers signed decimal integers); it prints the result, or `Divide by zero.`, or `Bad input.`; `quit` powers off. RISC-V will not trap on a zero divisor, so the program must check. Write the test first, in Python, with random lines against a model: note that `/` and `%` in RISC-V **truncate toward zero**, as C does and as Python's do not.

## 30.15 Broken program

[`30-forgot-ra/`](../../debugging/broken/30-forgot-ra/): the program should print `Hello`, `World`, `Done.` and power off. It prints the first two lines and then does nothing, for ever. Nothing crashes. Use LLDB (§30.10) and look at `pc` and `ra`. The solution explains what the processor is doing, and why it never leaves.

## 30.16 Documentation exercise

1. In the Unprivileged ISA specification, find the encoding of `addi` (the I-type format). Cut the word `0x00150513` into its fields and say what instruction it is.
2. In the psABI's *Integer Calling Convention*, which registers must a function preserve? Check your answer against what clang emits for a function that calls another and uses its argument afterwards.
3. In the SBI specification, find the extension numbers for the legacy console and for the system reset extension. What do the bytes of the second spell?
4. From `dtb.py`'s output, or QEMU's `virt` documentation, write down the addresses of the test finisher, the CLINT, the UART, and RAM. Where are `mtime` and `mtimecmp` inside the CLINT?
5. In the NS16550 documentation (QEMU emulates the 16550A; the original is the National Semiconductor PC16550D datasheet, which Texas Instruments now publishes), what do bits 0, 5, and 6 of the line status register mean? What does an idle UART read as?

## 30.17 Summary

- RISC-V is an **open** instruction set. RV64 has 32 registers (`x0` is always zero), fixed 4-byte instructions in six formats, **no flags**, and only `load` and `store` touch memory.
- The calling convention: arguments and results in `a0`-`a7`; `s0`-`s11` and `sp` are preserved; `ra` holds the return address, so a function that calls another saves it. Forgetting to is the classic bug.
- Constants are built with `lui` + `addi` (watch the sign extension) and addresses with `auipc`; `la` and `call` expand to those. A compiler's default code model assumes addresses near zero: for RAM at `0x80000000`, C and Zig need `-mcmodel=medany`.
- A bare-metal program needs a **linker script** to place its sections, and sets up its own stack.
- Devices are **memory-mapped**. Polling the serial port's status register is the simplest driver; **reading a device register can change the device**.
- Exceptions and interrupts go to `mtvec`; `mcause` says why, `mepc` where, `mtval` the bad value; `mret` returns. An interrupt handler must preserve every register it uses (`mscratch` gives it room).
- Division by zero does not trap on RISC-V: it returns -1 (quotient) and the dividend (remainder).
- QEMU's gdb stub plus LLDB debugs a machine with no operating system.

## 30.18 Transfer: other languages

The program that runs on a bare machine is a fair test of what a language needs. I wrote the greeting of §30.5 in **C** ([`languages/hello.c`](languages/hello.c)) and in **Zig** ([`languages/hello.zig`](languages/hello.zig)). Both compile for `riscv64` with the tools already installed (clang 21.1.8 with LLD; Zig 0.17.1, which hands the linking to LLD) and run on the same QEMU:

<!-- expect: clang --target=riscv64 -march=rv64im -mabi=lp64 -mcmodel=medany -O1 -ffreestanding -nostdlib -fuse-ld=lld -Wl,-T,virt.ld -o languages/hello_c.elf languages/hello.c && qemu-system-riscv64 -machine virt -bios none -kernel languages/hello_c.elf -nographic -serial stdio -monitor none -display none => Hello from C on RISC-V! -->
```console
$ clang --target=riscv64 -march=rv64im -mabi=lp64 -mcmodel=medany -O1 -ffreestanding -nostdlib -fuse-ld=lld -Wl,-T,virt.ld -o hello_c.elf hello.c
$ qemu-system-riscv64 -machine virt -bios none -kernel hello_c.elf -nographic -serial stdio -monitor none -display none
Hello from C on RISC-V!
```

They need what the assembly needed: a stack pointer and a call to `main` (the three-line `_start` in each, naked: a function with no prologue, since C and Zig assume a stack exists), the UART address as a `volatile` pointer so the compiler does not remove the polling loop, and the linker script. The programs are **113 bytes** (C, `-O1`) and **215 bytes** (Zig, `ReleaseSmall`) of code and data, against 104 for the assembly, which is not a fair comparison (the compilers add alignment and the Zig one keeps a few safety checks), but shows that the compiler's output is of the same order as what a person writes.

Something instructive happens if you leave out `-mcmodel=medany`:

<!-- expect: clang --target=riscv64 -march=rv64im -mabi=lp64 -O1 -ffreestanding -nostdlib -fuse-ld=lld -Wl,-T,virt.ld -o languages/hello_c.elf languages/hello.c 2>&1 => relocation R_RISCV_HI20 out of range -->
```console
ld.lld: error: ... relocation R_RISCV_HI20 out of range: 524288 is not in [-524288, 524287]; references '.L.str'
```
The compiler's default **code model** (`medlow`) builds addresses with `lui` + `addi`, which reach only the lowest and highest 2 GiB of the address space: an address of `0x80000000` is one bit too far. `medany` builds them with `auipc` (relative to the program counter), as our `la` did. The same message appears from Zig until you pass `-mcmodel medany`. The lesson is the one of Chapter 24 again: a linker error is a fact about addresses, and here the address is a fact about the machine.

I did not try **Rust**: no RISC-V target is installed on this machine, and I did not install one. I believe Rust has a bare-metal target for it (`riscv64gc-unknown-none-elf`), but that is from memory, not from its documentation or a run.

**OSE milestone:** the chapter reimplements one OSE rule on bare hardware again, the ability modifier, in about 160 lines and with a command line, in the same spirit as Chapter 27's boot sector.
