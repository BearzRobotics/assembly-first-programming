# Chapter 27 — Legacy BIOS: A Bootable Interactive Program

**Prerequisites:** Chapters 2 to 9 (registers, memory, flags, loops, functions) and Chapter 24 (what a linker does). Chapters 10 to 25 are not needed. This is the first of four short **capstone** chapters, which show the same ideas on machines that are not a Linux process. They give fewer instructions than the earlier chapters and expect more reading of documentation.

**By the end of this chapter you can:**
- Explain what happens between pressing the power button and the first instruction of *your* code.
- Write a **boot sector**: 512 bytes that a PC's firmware loads and runs with no operating system.
- Explain **real mode**: why the processor starts there, what its 16-bit registers and **segmented addresses** are, and what the protected mode that Linux uses forbids.
- Use BIOS services (`INT 10h` for the screen, `INT 16h` for the keyboard) and read a disk sector (`INT 13h`).
- Build a flat binary with `llvm-mc` and `ld`, run it in QEMU, and test it by typing keys into the virtual machine and reading its screen back.
- Debug a program that has no operating system under it.

This chapter does not build a kernel or a filesystem. The goal is to meet the machine with nothing in between.

## 27.1 What runs first

Every program in this book so far ran inside a process: the kernel had already set up memory, loaded the file, and given the program a stack. Before there was a kernel, something had to start it. On a PC with a traditional **BIOS** (Basic Input/Output System, the firmware stored on the motherboard), the sequence is:

1. The processor starts in a fixed state and runs the firmware.
2. The firmware tests and initializes the hardware.
3. It looks for a **boot device**. It reads the **first sector** (512 bytes) of the disk.
4. If bytes 510 and 511 of that sector are `55 AA` (the **boot signature**), the firmware copies the sector to memory at address `0x7C00` and **jumps there**.

Your code is that sector. It is everything: there is no `_start` provided by anyone, no stack, no `exit`. Whatever the firmware left in the registers is what you have.

> **Look it up.** The OSDev wiki's pages [MBR (x86)](https://wiki.osdev.org/MBR_(x86)), [Boot Sequence](https://wiki.osdev.org/Boot_Sequence), and [Real Mode](https://wiki.osdev.org/Real_Mode) describe this from the point of view of people writing operating systems. (That site blocks automated link checkers, so it appears as "blocked" in this book's link check; it is a normal public page.) The processor's side is the Intel manual, Volume 3, chapter *Processor Management and Initialization* (reset state) and the chapter on real-address mode.

### The smallest boot sector

File: [`hello_boot.asm`](hello_boot.asm).

```gas
.code16
.intel_syntax noprefix

.text
.globl _start
_start:
    cli                             # no interrupts while the stack is being set up
    xor   ax, ax
    mov   ds, ax                    # segments: everything at segment 0, so an offset IS the address
    mov   es, ax
    mov   ss, ax
    mov   sp, 0x7C00                # the stack grows DOWN from the boot sector, away from our code
    sti
    mov   si, offset message
.Lnext:
    lodsb                           # al = [ds:si], si = si + 1
    test  al, al
    jz    .Lhalt
    mov   ah, 0x0E                  # BIOS teletype output: print al, advance the cursor
    mov   bx, 0x0007                # page 0, light grey
    int   0x10
    jmp   .Lnext
.Lhalt:
    hlt                             # wait for an interrupt ...
    jmp   .Lhalt                    # ... and wait again, forever

message: .asciz "Hello from a boot sector!\r\n"

.org 510                            # pad with zeros up to byte 510 ...
.word 0xAA55                        # ... and the signature the BIOS looks for (bytes 55 AA)
```

Everything new:

- **`.code16`** tells the assembler to produce 16-bit code (§27.2).
- **No `syscall`.** The program asks the firmware for a service with `int 0x10`, a *software interrupt*: it jumps through a table of addresses that the BIOS filled in (§27.5).
- **Setting up the segments and stack** by hand. The BIOS makes no promise about the values in `ds`, `es`, `ss`, and `sp`, so a boot sector sets them all.
- **`hlt`** stops the processor until the next interrupt. It is how a program with nothing left to do avoids burning the processor.
- **`.org 510` and `.word 0xAA55`** pad the image to byte 510 and write the signature. `0xAA55` written as a little-endian 16-bit word is the byte sequence `55 AA`.

### Build, run, look

<!-- expect: make -s clean; env -u MAKEFLAGS make hello_boot.bin 2>&1 => llvm-mc -filetype=obj -triple=i386-unknown-none -g -o hello_boot.o hello_boot.asm -->
<!-- expect: make -s clean; env -u MAKEFLAGS make hello_boot.bin 2>&1 => ld -m elf_i386 -Ttext=0x7C00 --oformat=binary -o hello_boot.bin hello_boot.o -->
<!-- expect: make -s hello_boot.bin >/dev/null 2>&1; wc -c < hello_boot.bin => 512 -->
<!-- expect: make -s hello_boot.bin >/dev/null 2>&1; xxd hello_boot.bin | tail -1 => 000001f0: 0000 0000 0000 0000 0000 0000 0000 55aa  ..............U. -->
```console
$ make hello_boot.bin
llvm-mc -filetype=obj -triple=i386-unknown-none -g -o hello_boot.o hello_boot.asm
ld -m elf_i386 -Ttext=0x7C00 --oformat=binary -o hello_boot.bin hello_boot.o
$ ls -l hello_boot.bin
-rwxr-xr-x 1 dakota dakota 512 Nov  6 23:21 hello_boot.bin
$ xxd hello_boot.bin | tail -1
000001f0: 0000 0000 0000 0000 0000 0000 0000 55aa  ..............U.
$ make run-hello_boot          # a QEMU window opens; close it to leave
```

The three tools in the build line:

- **`llvm-mc -triple=i386-unknown-none`** assembles for a 32-bit x86 target with no operating system; `.code16` in the source switches the instruction encoding to 16 bits. The object file is ELF, like every other in this book.
- **`ld -Ttext=0x7C00`** places the code at the address where the BIOS will load it. Every `offset message` in the program is an address inside the sector, and `0x7C00` must be added to it for the result to be right: that is what the linker's relocations (Chapter 24) do.
- **`--oformat=binary`** writes the bytes of the sections and nothing else: no ELF header, because the firmware does not understand ELF. The file is the sector.

QEMU is a program that behaves like a whole computer. `qemu-system-x86_64 -drive format=raw,file=hello_boot.bin` starts a PC, whose firmware (SeaBIOS) loads the first sector of the "disk" and runs it. The window shows a few lines from the firmware (`Booting from Hard Disk...`) and then:

```text
Hello from a boot sector!
```

Disassembling the *final* file is a little different from disassembling an object file, because nothing says where it will be loaded:

<!-- expect: make -s hello_boot.bin >/dev/null 2>&1; objdump -D -b binary -m i8086 -M intel --adjust-vma=0x7c00 hello_boot.bin | sed -n 7,22p => 7c00:	fa                   	cli -->
<!-- expect: make -s hello_boot.bin >/dev/null 2>&1; objdump -D -b binary -m i8086 -M intel --adjust-vma=0x7c00 hello_boot.bin | sed -n 7,22p => 7c0d:	be 21 7c             	mov    si,0x7c21 -->
<!-- expect: make -s hello_boot.bin >/dev/null 2>&1; objdump -D -b binary -m i8086 -M intel --adjust-vma=0x7c00 hello_boot.bin | sed -n 7,22p => 7c10:	ac                   	lods   al,BYTE PTR ds:[si] -->
```console
$ objdump -D -b binary -m i8086 -M intel --adjust-vma=0x7c00 hello_boot.bin | sed -n 7,22p
    7c00:	fa                   	cli
    7c01:	31 c0                	xor    ax,ax
    ...
    7c0d:	be 21 7c             	mov    si,0x7c21
    7c10:	ac                   	lods   al,BYTE PTR ds:[si]
```

`-b binary -m i8086` tells GNU `objdump` that the file is raw 16-bit code, and `--adjust-vma` where it will be. Note `mov si, 0x7c21`: the linker added `0x7C00` to the object's offset `0x21`. (`llvm-objdump` has no 16-bit mode: `llvm-objdump -M i8086` is rejected with "Unrecognized disassembler option", and without it a 16-bit program is shown as nonsense, as 32-bit code. Use GNU `objdump` for this chapter's disassembly.)

## 27.2 Real mode: the processor's first mode

When an x86 processor starts, it is in **real mode**, no matter how modern it is. It behaves like a 1978 Intel 8086, with some additions (§27.4). The reason is compatibility: the same firmware and boot code that ran on the oldest PCs still runs, and the later modes are *entered* from real mode by code that sets them up, which is what an operating system's loader does.

In real mode:

- The general registers are **16 bits wide**: `ax`, `bx`, `cx`, `dx`, `si`, `di`, `bp`, `sp`. The 64-bit registers of the rest of this book do not exist yet.
- Only about **1 MiB** of memory can be addressed (§27.3).
- There is **no protection**: any code can write any memory, execute any instruction, and talk to any hardware port. Nothing separates the program from the firmware, and nothing stops a bug from overwriting the interrupt table.
- The firmware's services are called by **interrupts**: `int 0x10` jumps through the entry numbered `0x10` in the **interrupt vector table**, a table of 256 four-byte entries at address 0 that the BIOS fills with the addresses of its routines.

**What protected mode forbids.** The Linux programs in Chapters 2 to 25 ran in **protected mode** (in 64-bit form, "long mode"), at the lowest privilege level, "ring 3". The kernel runs in ring 0. Several of the instructions used in this chapter are forbidden to ring 3 and make the processor raise a fault. I tried three on a Linux program ([`privileged.asm`](privileged.asm)):

<!-- expect: make -s priv1 priv2 priv3 >/dev/null 2>&1; ./priv1 >/dev/null 2>&1; echo $? => 139 -->
<!-- expect: make -s priv1 priv2 priv3 >/dev/null 2>&1; ./priv2 >/dev/null 2>&1; echo $? => 139 -->
<!-- expect: make -s priv1 priv2 priv3 >/dev/null 2>&1; ./priv3 >/dev/null 2>&1; echo $? => 139 -->
```console
$ make priv1 priv2 priv3 && ./priv1; echo $?          # hlt
Segmentation fault
139
$ ./priv2; echo $?                                     # in al, 0x60   (read a hardware port)
139
$ ./priv3; echo $?                                     # int 0x10      (the BIOS interrupt)
139
```

All three killed the process with `SIGSEGV`, exactly as `hlt` was the instruction that parked the boot sector without harm. (The kernel reports any such fault, whatever its real cause, as a segmentation fault.) That is why a Linux program must ask the kernel to do anything involving hardware, and why the boot sector, which *is* the lowest layer, can do it directly. It is also why Chapter 25's Windows section says that direct `syscall` is not the supported interface there: the layer that owns the hardware decides which doors exist.

## 27.3 Segmented addresses

A 16-bit register holds 65,536 values, which would address only 64 KiB. The 8086 had 20 address lines (1 MiB). To reach all of them with 16-bit registers, an address is written as two numbers, a **segment** and an **offset**:

> **physical address = segment × 16 + offset**

Multiplying by 16 is shifting left by four bits, so the segment supplies bits 4 to 19 and the offset the low bits, and the two overlap. The consequence is that **one physical byte has many names**: `0050:0000` and `0000:0500` are both physical address `0x00500`. [`segments.asm`](segments.asm) shows this with the machine rather than with a diagram:

```gas
    mov   ax, 0x0050
    mov   es, ax
    mov   byte ptr es:[0x0000], 'Z' # write through the name 0050:0000 ...
    xor   ax, ax
    mov   es, ax
    mov   al, es:[0x0500]           # ... read through the name 0000:0500
```

```console
$ make segments.bin && python3 -I check_bios.py   # or: make run-segments
0050:0000 and 0000:0500 are one byte. Written Z, read: Z                       A
B800h * 16 = 0x000B8000
eax = 12345678h; the high half: 0x1234
The A at the top right was written to B800:009E.
```

The `es:` in the instruction is a **segment override**: by default a data access uses `ds`, code uses `cs`, and the stack uses `ss`. The program also computes `0xB800 × 16 = 0xB8000` by shifting, and the last line writes directly into the screen: physical `0xB8000` is the **text-mode screen**, 80 columns by 25 rows of 2-byte cells (a character code and a color attribute). `mov word ptr es:[79*2], 0x1F41` with `es = 0xB800` puts a white-on-blue `A` in the top right corner, and it is the `A` at the end of the first output line above. `INT 10h` does the same thing for you with more bookkeeping.

Two **memory models** follow from this. In the **flat** model, used by every program in this chapter, all segment registers are set to the same value (0) and an offset is the whole address: simple, and limited to the 64 KiB a 16-bit offset reaches. In the **segmented** model, a program changes segment registers to reach more than 64 KiB (as `es` did above). Larger programs for this mode had "near" pointers (an offset) and "far" pointers (a segment and an offset); the 16-bit C compilers of the 1980s were organized around that distinction.

The first megabyte of a PC is divided by convention:

| Physical address | What is there |
|---|---|
| `0x00000`–`0x003FF` | the **interrupt vector table**: 256 entries of 4 bytes (offset, then segment) |
| `0x00400`–`0x004FF` | the **BIOS data area** (for example, the current video mode at `0x449`) |
| `0x07C00`–`0x07DFF` | **your boot sector**, loaded by the firmware |
| `0xA0000`–`0xBFFFF` | video memory (`0xB8000` is the text screen) |
| `0xC0000`–`0xFFFFF` | ROM: the video BIOS and the system BIOS |

I checked several entries of this table on the QEMU machine by reading its memory (`check_bios.py`): the BIOS data area byte at `0x449` is `3` (video mode 3, the 80×25 text mode); the vector for `INT 10h` points to `C000:563F` (the video BIOS in ROM) and the one for `INT 16h` to `F000:E82E` (the system BIOS in ROM); and a copy of the boot sector is at `0x7C00`, signature included. The addresses inside the ROMs are SeaBIOS's; a different BIOS has different ones.

## 27.4 Registers, and 32-bit instructions in a 16-bit world

In real mode the instructions you know still work, in their 16-bit form: `mov ax, bx`, `add`, `cmp`, `jb` and the conditional jumps (Chapter 5), `imul bx, bx, 10`, `div bx` (which divides `dx:ax` by `bx` and returns the quotient in `ax` and the remainder in `dx`). The 32-bit registers are available too, through an **operand-size prefix** (`0x66`) that the assembler adds when a 32-bit register appears:

<!-- expect: make -s segments.o >/dev/null 2>&1; objdump -d -M i8086,intel segments.o | grep 12345678 => 5e:	66 b8 78 56 34 12    	mov    eax,0x12345678 -->
```console
$ objdump -d -M i8086,intel segments.o | grep 12345678
  5e:	66 b8 78 56 34 12    	mov    eax,0x12345678
```

That is `mov ax, imm16` (`B8`) turned into `mov eax, imm32` by the prefix `66`: this is how 16-bit code, and C compilers like `clang -m16` (§27.9), use 32-bit values. The 64-bit registers (`rax`...) cannot be used until the processor is switched to long mode, which is the job of the code between a boot sector and a kernel.

### An `llvm-mc` surprise: 16-bit `call` and `ret`

In `.code16` code, the Intel-syntax `call label` and `ret` of `llvm-mc` are assembled in their **32-bit** form:

```text
call label  ->  66 E8 <4 bytes>      ret  ->  66 C3
```

They pair with each other, so a program using only them works, and I did not notice at first. But they push *four* bytes of return address instead of two and they cost bytes in a program whose limit is 510. The 16-bit forms are `E8 <2 bytes>` and `C3`; `llvm-mc` produces them for the AT&T spellings `callw` and `retw`. [`real16.inc`](real16.inc) wraps that in two macros:

```gas
.macro call16 target
    .att_syntax prefix
    callw \target
    .intel_syntax noprefix
.endm
.macro ret16 ...
```

The programs of this chapter write `call16` and `ret16`. `check_bios.py` disassembles each program and fails if it finds a `66`-prefixed call or return (`calld`/`retd`).

## 27.5 Talking to the BIOS

A **software interrupt** `int n` pushes the flags and the return address, then jumps to the address stored in entry `n` of the vector table. The BIOS routine does its work and returns with `iret`. Arguments go in registers, in the way the BIOS documents. The two services this chapter needs:

| Call | Register input | What it does |
|---|---|---|
| `INT 10h`, `AH = 00h` | `AL` = mode | set the video mode (mode 3: 80×25 text, which also clears the screen) |
| `INT 10h`, `AH = 0Eh` | `AL` = character, `BH` = page, `BL` = color | **teletype output**: print the character at the cursor and advance it (`\r` moves to column 0, `\n` down a line, backspace `8` left) |
| `INT 16h`, `AH = 00h` | | wait for a key; returns `AL` = ASCII code, `AH` = scan code |
| `INT 13h`, `AH = 02h` | `AL` = count, `CH`/`CL`/`DH` = cylinder/sector/head, `DL` = drive, `ES:BX` = buffer | read sectors; carry flag set on error, error code in `AH` (§27.7) |

> **Look it up.** Ralf Brown's interrupt list is the classic reference, mirrored at [ctyme.com](https://www.ctyme.com/rbrown.htm): [INT 10h](https://www.ctyme.com/intr/int-10.htm), [INT 16h](https://www.ctyme.com/intr/int-16.htm), [INT 13h](https://www.ctyme.com/intr/int-13.htm). Read the entry for `INT 10h AH=0Eh` and find which register holds the page number.

**What a BIOS call changes.** The BIOS documents which registers a call changes; most are preserved. I tested `INT 10h AH=0Eh` on this machine's SeaBIOS: with sentinel values in `cx`, `dx`, `si`, `di` and `bp`, all five came back unchanged. That is a property of this BIOS; the interface does not promise it, and a program written for many machines should not rely on it. The registers that *your own* routines change are your responsibility, which the next section's bug makes clear.

## 27.6 The program: OSE modifiers with no operating system

File: [`boot_modifier.asm`](boot_modifier.asm). It is the OSE ability-modifier rule (3–8: −1, 9–12: 0, 13–18: +1) as a boot sector. Type a score, press Enter, read the modifier. `q` quits. It uses everything above: it sets up its stack, clears the screen with `INT 10h`, prints strings with a `print` routine built on `INT 10h AH=0Eh`, and reads keys with `INT 16h`.

```console
$ make boot_modifier.bin && make run-boot_modifier
OSE ability modifier - boot sector edition
Score (3-18, q quits): 12
Modifier: 0
Score (3-18, q quits): 2
Score must be 3 to 18.
Score (3-18, q quits): 17
Modifier: +1
Score (3-18, q quits): Bye.
```

The shape is Chapter 6's main loop and Chapter 10's input handling in 331 bytes of the 510 available:

- **`read_number`** reads keys until Enter. A digit is echoed and added to the running total (`number = number × 10 + digit`, with `imul bx, bx, 10`); a **third digit is ignored**, **other keys are ignored**, **Backspace** removes the last digit (the total is divided by 10, and the screen shows backspace, space, backspace: move left, blank the cell, move left again) and `q` ends the program. It returns the total in `bx` and the digit count in `cx`.
- **`main`** refuses an empty line, a score below 3 or above 18, and otherwise chooses the string for the modifier with three compares.
- **`print`** and **`put_char`** are the output routines. Their comment lists the registers they change, as Chapter 9 taught: *Changes: ax, si (bx is saved and restored)*. The "bx is saved" part is the lesson of §27.8.

### Testing a program that has no operating system

There is no `strace`, no exit status, and nothing to pipe into. The program's output is the *screen*, and its input is the *keyboard*; so the test types keys into the virtual machine and reads the screen back. QEMU can do both through its **monitor**, a command channel (here a Unix socket), and [`qemu_screen.py`](qemu_screen.py) wraps it in about 60 lines:

- `-display none -monitor unix:SOCKET,server,nowait` starts a PC with no window and a monitor.
- `sendkey KEY` types a key as if on the keyboard.
- `pmemsave 0xb8000 4000 "FILE"` copies the text screen, physical `0xB8000` onward (§27.3), into a file; the characters are every second byte.

```python
with Machine("boot_modifier.bin") as m:
    m.type("12\n"); m.type("2\n"); m.type("17\n")
    print("\n".join(m.screen()))
```

The test, [`check_bios.py`](check_bios.py), runs every score from 3 to 18 and checks the modifier, tries 2, 19, 0, 99 and an empty line, the ignored key and the third digit, Backspace, and `q`. The same technique would test any program that draws on the screen; `m.memory(address, length)` reads any physical memory too, which is how the tests of §27.3 and §27.7 check the machine itself. (Two practical notes from building it. QEMU's `pmemsave` takes the file name in double quotes, otherwise it parses the path as an expression and complains `invalid char 't' in expression`. And the image must be opened with `-snapshot`, so QEMU cannot modify it and leftover QEMU processes do not lock it.)

## 27.7 Optional stretch: reading a sector, and a second stage

One sector is not much. Real boot loaders use the first sector only to load more. File [`stage1.asm`](stage1.asm) reads the **second sector** into memory at `0x7E00` (right after the boot sector in memory) with `INT 13h AH=02h` and jumps to it; [`stage2.asm`](stage2.asm) is that second sector.

```gas
    mov   [boot_drive], dl          # the BIOS passes the drive number it booted from in dl: remember it
    ...
    mov   ah, 0x02                  # function 02h: read sectors
    mov   al, 1                     # how many
    mov   ch, 0                     # cylinder 0
    mov   cl, 2                     # sector 2 (sectors count from 1; sector 1 is this boot sector)
    mov   dh, 0                     # head 0
    mov   dl, [boot_drive]
    mov   bx, STAGE2                # es:bx = where to put the data
    int   0x13
    jc    .Lfailed                  # carry flag set = error; ah holds the error code
    mov   ax, STAGE2
    jmp   ax                        # run what we loaded
```

The disk image is the two files joined: `cat stage1.bin stage2.bin > disk.img`, and stage 2 is linked with `-Ttext=0x7E00`, because that is where it will run.

```console
$ make disk.img && make run-disk
Stage 1: reading sector 2...
Stage 2: running from sector 2, at address 7E00h.
```

Three details. `dl` holds the boot drive at entry, and only there; save it before anything changes `dx`. `INT 13h` reports failure in the **carry flag** (set means error), the way many BIOS calls do, and `jc` tests it. And `jmp 0x7E00` as written in many tutorials is not accepted by `llvm-mc` in Intel syntax, which is why the program loads the address into `ax` and jumps through the register.

The test also runs `stage1.bin` *alone*, as a disk with no second sector: the read fails, and the program prints `Disk read failed.` The failure path is tested, not only the success.

## 27.8 The bug: a register the callee changes

The first version of `boot_modifier.asm` worked on none of its inputs. Every score got the same answer, `Modifier: -1`, even `2`, which should have been refused. It is a broken program in this book: [`27-clobbered-register`](../../debugging/broken/27-clobbered-register/), with the diagnosis in the solution. It is the Chapter 9 lesson again, with fewer registers to hide in: the number being read was kept in `bx`, and `put_char` and `print` set `bx` to `0x0007` (page 0, grey) for the BIOS before they returned.

## 27.9 What this is not

A boot sector is a toy operating system in the sense that it has the whole machine, and in no other sense. Missing: any protection; any memory management; any filesystem; a way to run a second program; any driver but the BIOS; and, since the BIOS interfaces are 16-bit and slow, any performance. A real loader would, among other things, enable the A20 line to reach above 1 MiB, switch to protected mode and then long mode, set up page tables, and load a kernel. Those steps are the subject of the OSDev wiki and of other books, and everything in them uses the skills of this book: registers, memory, tables, flags, and reading a manual.

BIOS is also **legacy**. Modern PCs use UEFI (Chapter 28), and many offer BIOS only as a "compatibility mode". I chose the BIOS first because it is the simplest thing that can run your code, and because its model (a sector, an interrupt table, a text screen) is small enough to hold in your head.

## 27.10 Guided exercises

Solutions are in `exercises/solutions/ch27/` (`python3 -I check_ch27.py` builds and runs them in QEMU).

1. **Colors.** Change `hello_boot.asm` to use the color `0x1E` (yellow on blue) in the `bl` register of the `INT 10h AH=0Eh` call, and look at the result. Does the color change? (Read the `INT 10h AH=0Eh` entry for what `BL` means, and test.) Then write the characters directly into video memory with `es = 0xB800`, as `segments.asm` does, with an attribute byte for each cell.
2. **Count the bytes.** How many bytes of the 510 does `hello_boot.asm` use? Use `nm -n` on the object or `size`. Add a second message and see how the number changes.
3. **A new key.** Make `boot_modifier.asm` print a roll of 3d6 (a number from 3 to 18) when you press `r` at the prompt. You need a pseudo-random number: the BIOS keeps a tick counter (`INT 1Ah`, `AH = 0`), which can seed a small generator. What does `read_number` need to do to return to `main` with a command instead of a number?
4. **Aliases.** Predict which of these name the same physical byte as `0000:0500`: `0040:0100`, `0050:0000`, `0001:04F0`, `0000:0500`, `0100:F500`. Then check with a program, as `segments.asm` does (write through one, read through another).
5. **A 32-bit constant.** Using `eax` and `shr`/`shl`, print the 32-bit number `0xDEADBEEF` in hex with `print_hex16` called twice. Disassemble and find the `66` prefixes.
6. **A third sector.** Extend `stage1.asm` to read *two* sectors (al = 2) and put a message in the third sector too. Where does the second sector have to end?

## 27.11 Independent challenge

Write a boot sector that asks for **two** ability scores and prints which one is higher (or "equal") together with each one's modifier. Reuse `read_number` and `print`. It must refuse invalid scores as `boot_modifier.asm` does. Write the test with `qemu_screen.py` first, including the case where the same score is typed twice.

## 27.12 Broken program

[`27-clobbered-register/`](../../debugging/broken/27-clobbered-register/): every score gets `Modifier: -1`, and `2` is accepted. Reason from the symptom: what do the answers have in common, and where does that value come from? The solution explains how to find it without a debugger, and why the fix belongs in the callee.

## 27.13 Documentation exercise

1. In the Intel manual (Volume 2), find the entry for `INT n`. In real-address mode, what does it push, and what does `IRET` pop?
2. In Ralf Brown's list, find `INT 10h AH=0Eh`. Which register holds the page number? Which character codes does it treat specially?
3. In the Intel manual, find the *Operation* section of `LODSB`. What does the direction flag change, and why does `boot_modifier.asm` execute `cld`?
4. Find the memory map of the first megabyte in the OSDev wiki and compare it with the table in §27.3. Which region did the wiki mention that this chapter did not?
5. In `man qemu-system-x86_64` (or the QEMU monitor documentation), find what `-snapshot` does and what `-no-reboot` does. Why do the tests use both?

## 27.14 Summary

- A PC with a BIOS loads the first 512-byte sector of the boot disk to `0x7C00` and jumps to it if bytes 510–511 are `55 AA`. Your code is all there is.
- The processor starts in **real mode**: 16-bit registers, a 1 MiB address space, no protection. Linux runs programs in protected mode, where `hlt`, port I/O, and BIOS interrupts are forbidden to ordinary programs (all three killed a Linux program with SIGSEGV).
- A real-mode address is **segment × 16 + offset**; one byte has many names. `B800:0000` is the text screen.
- The BIOS provides services through **software interrupts**: `INT 10h` for the screen, `INT 16h` for the keyboard, `INT 13h` for disks.
- Build with `llvm-mc` (`.code16`) and `ld -Ttext=0x7C00 --oformat=binary`; disassemble the result with GNU `objdump -b binary -m i8086`.
- `llvm-mc` assembles Intel `call` and `ret` in `.code16` with 32-bit operand size; `real16.inc`'s `call16`/`ret16` give the 16-bit forms.
- A program with no operating system is tested through its screen and keyboard: QEMU's monitor can type keys and dump the text screen.
- A routine's contract (which registers it changes) matters most where registers are few: preserve what callers might keep.

## 27.15 Transfer: other languages

A language is not tied to the operating system, only to a convention for starting, and a boot sector has none, so it is a fair test of what a language needs. I wrote the hello boot sector in **C** ([`c/boot.c`](c/boot.c) and `c/link.ld`; `make -C c`). `clang -m16 -ffreestanding` produces code that runs in real mode, with the BIOS call in inline assembly:

```c
static void put_char(char c) {
    __asm__ volatile("int $0x10" : : "a"((unsigned short)(0x0E00 | (unsigned char)c)), "b"(0x0007));
}
__attribute__((section(".text.start"), noreturn)) void _start(void) {
    __asm__ volatile("cli; xor %%ax,%%ax; mov %%ax,%%ds; mov %%ax,%%es; mov %%ax,%%ss; mov $0x7c00,%%sp; sti" ::: "ax");
    for (const char *p = "Hello from C in real mode!\r\n"; *p; p++) put_char(*p);
    for (;;) __asm__ volatile("hlt");
}
```

It builds into 86 bytes of code (the image is padded to 512), boots in QEMU, and prints its message (checked by `check_bios.py`). The assembly it contains is the same: the stack set-up is still inline assembly, since C assumes a stack exists, and the BIOS call is a single inline `int $0x10`. Looking at the code clang generated (`make -C c size`) shows the 16-bit/32-bit mixture of §27.4: the compiler uses `ecx` and `ebx` for ordinary values with `66`-prefixed instructions (`mov ecx,0xffffffe4`, `or eax,0xe00`) and a `67` prefix for a 32-bit address (`mov al, [ecx+0x1d]`), and it does not know which segments are set. The C language says nothing about a stack, a segment, or `INT 10h`; what it adds is names, types, and loops. It saves typing and the compiler's choices are the ones to read.

I did not try the same in Rust or Zig. As far as I know both have 32-bit x86 freestanding targets but no 16-bit real-mode target; if you need one, assembly or `clang -m16` is the path, and a Rust or Zig program is more likely to appear later in a boot process, after a loader has entered protected or long mode. (I did not check this against their current documentation.)

**OSE milestone:** none. The chapter reimplements one OSE rule on bare hardware: the ability modifier, in 331 bytes.
