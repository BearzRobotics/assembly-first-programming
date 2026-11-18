# Chapter 20 — Embedded Systems

<!-- diagrams: 7 -->

**Prerequisites:** [Book 1, Chapter 29 (Arduino)](../../../book_001/chapters/29-arduino/README.md) and [Chapter 30 (RISC-V)](../../../book_001/chapters/30-riscv/README.md) (the same two machines in assembly: this chapter does not repeat their instruction-level material), this book's Chapter 19 (registers, `volatile`, the idea of a device) and Chapter 3 (Zig). Chapter 18 (interrupts) comes next in spirit; this chapter polls.

**By the end of this chapter you can:**
- Say what makes a system *embedded* (the program is the whole system, memory is counted in kilobytes, and the hardware is whatever the board has) and what that changes about how you write and test code.
- Write the **startup code** of three different processors, say which one needs assembly and why, and show with a debugger what a missing `.bss` clear does.
- Read a **linker script** and the sizes of a firmware image, and say where every variable lives: flash, RAM, or nowhere (the stack).
- Drive the standard small peripherals (**UART**, **GPIO**, **timer**) from Zig on two processors, and write **SPI** and **I²C** masters once, generically, so that one driver serves every chip it is compiled for.
- Compile **one Zig program for four processors** from one `build.zig`, run what can run here, and say exactly what could not.
- Test embedded logic **on the host**, against a simulated chip, before any board is involved.

An **embedded system** is a computer you do not think of as one: the controller in a thermostat, a charger, a printer, a car. Three things distinguish its software. It runs **without an operating system** (or with a very small one), so the program *is* the system. It has **very little memory**: the Arduino Uno's chip has 2,048 bytes of RAM, millions of times less than a laptop, and every byte is accounted for. And it is written for **specific hardware**: the program names the address of the serial port because there is no driver between it and the wire. [Chapter 19](../19-communicating-with-hardware/README.md) gave the vocabulary (registers, `volatile`, DMA); this chapter puts it in a setting where nothing else exists.

> **How this chapter was checked.** The RISC-V firmware runs under **QEMU 10.2.1** (`qemu-system-riscv64`, machine `virt`, no firmware: `-bios none`). The AVR firmware runs under **simavr** through the small runner of [Book 1, Chapter 29](../../../book_001/chapters/29-arduino/README.md), which reports every event in *simulated* time: the timings below are exact, repeatable, and do not depend on the speed of this machine. The 32-bit RISC-V and Cortex-M3 builds were **built but not run**: this machine has neither `qemu-system-riscv32` nor `qemu-system-arm`; what the tests check about them is what the files say about themselves. The debugger is LLDB. Zig is 0.17.1. Every output shown was produced by the command above it and `make test` runs it again.

## 20.1 What is in the box

A **microcontroller** is a processor, its memory and its peripherals on one chip:

```text
   +--------------------------------------------------------------------+
   |  microcontroller                                                   |
   |   +-----------+     +-----------+      +--------------------------+ |
   |   |  CPU      |     | FLASH     |      |  peripherals             | |
   |   |  core     |<--->| program + |      |   UART   GPIO   TIMER    | |
   |   |           |     | constants |      |   SPI    I2C    ADC ...  | |
   |   |           |     +-----------+      |  (registers at fixed     | |
   |   |           |     +-----------+      |   addresses)             | |
   |   |           |<--->| RAM       |      +------------+-------------+ |
   |   |           |     | variables,|                   |               |
   |   +-----+-----+     | stack     |      pins  <------+               |
   |         |           +-----------+                                   |
   +---------+-----------------------------------------------------------+
        reset line, clock                      to the outside world
```

Three machines appear in this chapter, and they were chosen because they differ in the way that matters:

| | **ATmega328P** (Arduino Uno) | **RISC-V `virt`** (QEMU) | **Cortex-M3** (LM3S6965) |
|---|---|---|---|
| word size | 8 bit | 64 bit (and a 32-bit build) | 32 bit |
| program memory | 32 KiB flash, address space of its own | 16 MiB RAM, one address space | 256 KiB flash at 0 |
| data memory | 2 KiB RAM | the same RAM | 64 KiB RAM at `0x20000000` |
| first instruction | the vector at address 0 | the processor's boot ROM, then `0x80000000` | whatever the *vector table* says |
| how it is run here | simavr, simulated time | QEMU | **not run** |
| needs assembly at startup? | yes | yes | **no** |

The flash and RAM sizes of the AVR are from its data sheet and are enforced by the linker script below; those of the Cortex-M3 are the values for the Stellaris LM3S6965 as I remember them (I did not fetch the data sheet), which is one more reason the build for it is only a build.

**Harvard against von Neumann** is the first difference to take seriously. The AVR has *separate address spaces* for code and data: a pointer into RAM and a pointer into flash are different kinds of thing, an ordinary load cannot read flash, and a string literal that lives in flash must be *copied to RAM* before the program can use it as data (or read with a special instruction). The other two machines have one address space, so a constant in flash is read like any other memory.

## 20.2 Startup code: from reset to `main`

When the power comes on, a processor does one thing that nobody wrote: it loads its program counter (and sometimes more) from a fixed place. Everything else is the program's job, and the program's first job is to build the world a Zig function expects: **a stack**, **initialised variables** (`.data`), and **zeroed variables** (`.bss`).

```text
   RISC-V (virt)                AVR (ATmega328P)                Cortex-M3
   -------------                ----------------                ---------
   pc = 0x1000                  pc = 0x0000                     SP <- word 0 of the vector table
    (QEMU's boot ROM:           (the reset vector: one           pc <- word 1 (reset handler)
     a few instructions          jmp to our code)
     that jump on)                    |                                |
        |                             v                                v
   pc = 0x80000000              __reset:  (assembly)            reset():  (plain Zig)
    _start: (assembly)           clr r1; set SP;                  copy .data flash -> RAM
     la sp, __stack_top          copy .data flash -> RAM          zero .bss
     call kmain                  zero .bss                        main()
        |                        jmp main
        v
   kmain: (Zig) zero .bss; main()
```

The RISC-V and AVR columns need assembly, for different reasons. On RISC-V, `_start` runs with **no stack** (the stack pointer is whatever it was) and a Zig function needs one before its first instruction, so *something* that is not a Zig function must set `sp`. On the AVR the reset vector sits in a table of jump instructions at address 0, and the `.data` copy needs `LPM`, the instruction that reads flash, which Zig has no way to emit. The Cortex-M3 needs nothing: its hardware reads the stack pointer and the first instruction address *from a table in memory*, so the reset handler is an ordinary Zig function, and the only reason this chapter has an assembly startup at all is that the other two machines are less accommodating.

### 20.2.1 RISC-V

{{listing: src/start_rv.zig zig}}

`_start` is three instructions and a loop. `kmain` is Zig: it clears `.bss` (a loop over the bytes between two symbols the linker script defines) and calls `main()`. `dirtyBss` is a test aid, not a feature: **QEMU's RAM starts out all zero**, which would hide a missing clear. Real RAM starts with the last run's leftovers (after a reset) or noise (after power-up), so the control fills `.bss` with `0xA5` first. It is not a trick: it is the only way to see this bug here.

The firmware that the rest of the chapter uses reads three things about the machine and about itself, then leaves through the `sifive_test` device (a write of `0x5555` makes QEMU exit with status 0):

{{snippet: src/fw_rv.zig pub fn main | <end> zig}}

<!-- expect: python3 rvrun.py fw-rv64 => misa extensions: ACDFHIMSU -->

{{run: python3 rvrun.py fw-rv64}}

- **`mhartid`** is the number of the hardware thread, 0 on a single core.
- **`misa`** says which extensions this core implements, one bit per letter: here `A` (atomics), `C` (compressed instructions), `D` and `F` (floating point), `H` (hypervisor), `I` (the base integer set), `M` (multiply and divide), `S` and `U` (supervisor and user modes). The privileged-architecture specification that defines the register is not among the manuals cached for this book, so this decoding is the specification as I remember it, confirmed only by the letters matching what QEMU's default CPU is documented to have.
- **`counter is 42`** shows `.data` carried its initial value 41 into RAM before `main`. **`16 of 16 words are zero`** shows `.bss` was cleared, although RAM had been filled with `0xA5`.
- The delay is a loop on the **CLINT** timer: a 64-bit counter at `0x0200BFF8` that counts at 10 MHz (the `timebase-frequency` of the `virt` machine). It prints only *that* the wait was long enough, not how long it was: the real elapsed time depends on this machine.
- **`pool`** is the allocator of section 20.4.

Now the control: the same firmware built **without** the clearing loop (`fw-rv64-nobss`), started on the same dirty RAM:

<!-- expect: python3 rvrun.py fw-rv64-nobss => bss: 0 of 16 words are zero -->

{{run: python3 rvrun.py fw-rv64-nobss | sed -n 4p}}

Not one of the sixteen zeroed variables is zero. The program "works": it computes, prints and exits. It simply starts from garbage, which on a board is the bug that fails once a week.

### 20.2.2 AVR

{{listing: src/start_avr.zig zig}}

It is the longest startup of the three, and each part is a job the other machines do differently. `clr r1` sets up the **zero register** the compiler relies on. The two `out` instructions set the stack pointer (the AVR's is two 8-bit registers). The first loop copies `.data` from flash (`lpm` reads a byte at the address in `Z` and increments it) to RAM (`st X+` stores through `X`): this is the Harvard machine's price. The second loop zeroes `.bss`, and `jmp avr_main` leaves assembly.

What the two loops do, on the machines that keep their program and their variables in different memories:

```text
     FLASH (kept when the power is off)                 RAM (empty at power-up)
   +-------------------------------+              +---------------------------------+
   | vector table                  |              |                                 |
   | code  (.text)                 |              |  .data   (variables with        |
   +-------------------------------+   startup    |           initial values)       |
   | initial values of .data       |------------->|  <- copied here, byte by byte   |
   | (stored at LOADADDR(.data))   |   copies     +---------------------------------+
   +-------------------------------+              |  .bss    (zero-initialised)     |
        nothing for .bss: only                    |  <- the startup loop writes 0s  |
        its size is known                         +---------------------------------+
                                                  |  (free)                         |
                                                  |  stack: grows DOWN from the top |
                                                  +---------------------------------+
```

### 20.2.3 Cortex-M3

{{listing: src/start_thumb.zig zig}}

No assembly. The first two words of flash are not code but data the *hardware* reads: the initial stack pointer and the address of the reset handler (with bit 0 set, the "Thumb" marker, which every Cortex-M instruction address carries). The test checks that for the file we built: word 0 is `0x20010000`, the top of the 64 KiB of RAM, and word 1 is the reset handler's address, odd. **This is the shape of every Cortex-M program**, and it is the reason this architecture is popular for small systems: the one thing you cannot write in the language is *already done by the chip*. It could not be run here; the build and the vector table are the evidence.

## 20.3 The linker script: where things go

The linker needs to be told what the machine looks like. For the RISC-V `virt` machine, RAM is one block starting at `0x80000000` and the program is loaded there, so the whole script is a layout of sections in one region:

{{listing: rv.ld}}

- `KEEP(*(.text.boot))` puts the entry code **first**: the machine jumps to the start of RAM and expects code.
- `__bss_start` and `__bss_end` are *symbols with no storage*: they exist to give the startup loop its limits. `(NOLOAD)` says the section takes space in RAM but no bytes in the file.
- `. += 4096` reserves a stack *after* `.bss` and defines `__stack_top`. **The stack is in no section**: it is an address range nobody declared, which grows downward from `__stack_top` into `.bss` if it grows too far, with no warning. On small chips a stack overflow silently rewrites your variables; knowing how much stack you use is part of the job.

The AVR's script has the feature the RISC-V one lacks, a section with **two addresses**:

{{listing: avr.ld}}

`.data : { ... } > RAM AT > FLASH` means "this section **runs** at a RAM address, but is **stored** in flash". The *virtual* address (where the program looks for the variable) and the *load* address (where the byte sits in the image) differ, and `LOADADDR(.data)` is the symbol the startup loop copies from. The script also merges `.vectors` and the code into one `.text`, because the simulator and some programmers take the flash image from that section alone (the first version of this script kept the vectors in a section of their own, and simavr then printed garbage: the `.data` copy read the wrong bytes of flash. The fix was to merge them; I did not read simavr's source to say exactly why, and my guess is that it takes the flash image from `.text` and appends `.data` after it, so a four-byte section outside `.text` shifts everything).

What came out for the RISC-V firmware:

{{run: llvm-size zig-out/bin/fw-rv64.elf}}

and where its variables are (`b` is `.bss`, `d` is `.data`; the sizes are in hexadecimal):

{{run: llvm-nm -S -n zig-out/bin/fw-rv64.elf | grep -E ' [bBdD] (fw_rv|__bss|__data)'}}

`counter` is the 4 bytes of `.data`; `table` (64 bytes) and `pool_memory` (256) are the 320 bytes of `.bss`; the stack's 4096 bytes are not in the list at all.

The RISC-V firmware's RAM, drawn from the two commands above (the numbers are this build's):

```text
   0x80000000  +---------------------------+  <- the machine jumps here: .text.boot first
               | .text   code              |
               | .rodata constants         |
               | .eh_frame ...             |
   0x80000d4c  +---------------------------+
               | .data   counter (4 bytes) |  <- __data_start
   0x80000d50  +---------------------------+
               | .bss    table      (64)   |  <- __bss_start
               |         pool_memory (256) |
   0x80000e90  +---------------------------+  <- __bss_end
               | 4096 bytes: the stack's   |
               | room, in no section       |
   0x80001e90  +---------------------------+  <- __stack_top; sp starts here and grows downward
```

## 20.4 Memory is scarce: no heap

An embedded program usually has **no heap**. There is no operating system to ask for pages, a general-purpose allocator needs memory of its own and has failure modes (fragmentation, running out at the worst time) that a device in a wall cannot afford. The usual designs are *static allocation* (everything is a global) and, where lifetimes vary, a **fixed pool**. Zig's standard library has a pool that needs nothing from the system: `std.heap.FixedBufferAllocator` hands out pieces of a buffer you give it. The firmware does:

```zig
var pool_memory: [256]u8 align(8) = undefined;
var fba = std.heap.FixedBufferAllocator.init(&pool_memory);
```

and prints how much of its 256 bytes two allocations used (10 words and 100 bytes: `140`) and that a request for 200 more is refused (`yes`): **the allocator returns an error, it does not crash**, and the program decides what a refusal means. Exercise 5 shows why the order of the two allocations changes the total.

How big is the same program on different machines? `sizes.py` builds the same source (section 20.6) for four processors:

{{run: python3 sizes.py}}

The columns are `llvm-size`'s Berkeley format: `text` is code and constants, `data` and `bss` as above. (These tiny programs come out with `data` and `bss` of zero; the RISC-V firmware of this section is the one that has both.) The AVR build is *larger* than the 32-bit Cortex-M3 one even though the program is the same, because an 8-bit processor needs several instructions for every 16- or 32-bit operation, and the 8-bit chip has 32 KiB for it.

The AVR has one more cost: its linker script puts constants into `.data`, so every string literal exists **twice**, once in flash and once in RAM. The AVR firmware's two messages are 23 bytes of the chip's 2,048 (exercise 1). The alternative is to keep them in flash and read them with `LPM`, which is what `PROGMEM` does in C. Zig has address spaces for this (`addrspace(.flash)`), but in 0.17.1 I could not make the compiler emit `LPM` for a read from one (the first attempt produced ordinary loads from RAM addresses and printed zeros), so the firmware copies its constants and says so.

## 20.5 Peripherals: the registers of a small machine

Every peripheral is a few registers at fixed addresses; this is Chapter 19's story, smaller. Three of them cover most programs.

The `virt` machine's peripherals sit in the same address space as its RAM; the ones this firmware uses:

```text
   0x00001000  +--------------------------------------------+
               | boot ROM: QEMU's few instructions, first   |
   0x00100000  +--------------------------------------------+
               | power-off device (sifive_test): 0x5555     |
   0x0200BFF8  +--------------------------------------------+
               | CLINT mtime: 64-bit counter, 10 MHz        |
   0x10000000  +--------------------------------------------+
               | UART (ns16550): +0 data, +5 status bit 5   |
   0x80000000  +--------------------------------------------+
               | RAM (16 MiB here): the firmware is loaded  |
               +--------------------------------------------+
```

### UART

On the RISC-V `virt` machine the UART is an **ns16550** at `0x10000000`, with byte-wide registers: the transmit register at offset 0 and the line status at offset 5, whose bit 5 says the transmitter can take another byte. On the AVR it is **USART0**, whose registers are in the data space (`UCSR0A` at `0xC0`, `UDR0` at `0xC6`) and whose bit 5 of `UCSR0A`, `UDRE0`, plays the same part:

{{snippet: src/rv.zig pub fn putc | <pub fn print zig}}

{{snippet: src/avr.zig pub fn serialInit() | </// Timer 1 in CTC zig}}

The baud rate comes from a formula in the data sheet: `UBRR = fOSC / (16 · BAUD) − 1`. With 16 MHz and 9600 baud that is 103.17, so 103, and the real rate is 9615 baud (0.16% off, which a UART tolerates). The documentation exercise checks the formula by experiment.

### GPIO and timers on the AVR

A **GPIO** pin is a bit in a register: `DDRB` says which pins are outputs, `PORTB` sets their level. A **timer** is a counter the hardware increments by itself; the firmware uses **Timer 1** in *CTC* (clear on compare) mode so that its compare flag rises every millisecond: the clock is 16 MHz, the prescaler divides it by 64, so one tick is 4 µs and 250 ticks are 1 ms, hence `OCR1A = 249` (the counter counts from 0 to the compare value, which is 250 steps):

{{snippet: src/avr.zig /// Timer 1 in CTC | <pub fn sleepForever zig}}

and the firmware blinks the board's LED (PB5, pin 13) three times, 100 ms on and 100 ms off, with these delays:

{{snippet: src/fw_avr.zig pub fn main | <end> zig}}

QEMU's Arduino machine cannot show a pin from the outside, and a first attempt that used Timer 0 under it hung waiting for a flag that never rose (I did not look into why), so this runs under **simavr**, which reports each pin change in simulated time:

<!-- expect: ./out/simrun zig-out/bin/fw-avr.elf => LED B5 on -->

{{run: ./out/simrun zig-out/bin/fw-avr.elf}}

Read the timestamps. The greeting is complete at 10.319 ms (ten characters at 9600 baud take about 10.4 ms: the serial port is *slow*, and `putc` waits for it). The first two events at 10.321 ms are the pin becoming an output (low, because it was never written) and then being set high. The LED is on at 10.321, off at 110.322, on at 210.322: **100.001 ms** on and the same off, from a timer counting 1 ms ticks. The very last line is the closing message at 622.914 ms, and the run ends when the program executes `cli` then `sleep`: simavr stops when the processor sleeps with interrupts disabled, which is also how you park a real chip.

## 20.6 One program, four processors

The same source can be compiled for different processors if the parts that differ are isolated: startup, serial port, how to finish. `portable.zig` says which processor it is running on and sends one byte through the SPI driver of the next section, wired back to itself; each target's differences are three `switch`es on `builtin.cpu.arch`:

{{snippet: src/portable.zig fn putc | <// ---- the SPI driver zig}}

and `build.zig` builds it four times, with a different target, linker script and options for each:

{{snippet: build.zig const portable = | <// ---- unit tests zig}}

```text
                     one source: src/portable.zig  +  src/bus.zig
                                   |
        +-----------------+--------+--------+-----------------+
        v                 v                 v                 v
   riscv64-freestanding riscv32-freestanding thumb-freestanding avr-freestanding
   (rv.ld)              (rv.ld)              (thumb.ld)        (avr.ld, atmega328p)
        |                 |                 |                 |
   runs: QEMU virt    built, not run     built, not run     runs: simavr
```

Three things in `build.zig` are worth knowing. **Features are part of the target**: the RISC-V builds remove the `f` and `d` features (floating point), because a processor starts with its floating-point unit off and an instruction that uses it faults; the x86 guests of Chapter 19 removed SSE for the same reason. **Zig 0.17.1's bundled compiler runtime does not compile for AVR** (its sub-compilation fails with *address space 'flash' cannot cast into address space 'generic'*), and an executable normally links it; the AVR builds set `bundle_compiler_rt = false`, which is fine for a program that needs no 64-bit division or other runtime helper, and will not be for a program that does. And an ELF for the Cortex-M3 needs its entry symbol named (`reset`), or the linker warns that it cannot find `_start` and Zig counts a warning as a failure.

The two runs, and the file facts for the two that did not run:

<!-- expect: python3 rvrun.py hello-riscv64 => hello from riscv64 -->

{{run: python3 rvrun.py hello-riscv64}}

{{run: ./out/simrun zig-out/bin/hello-avr.elf}}

{{run: llvm-readelf -h zig-out/bin/hello-thumb.elf | grep -E 'Machine|Entry point'}}

{{run: llvm-objdump -s -j .vectors zig-out/bin/hello-thumb.elf | tail -2}}

The four bytes of word 0 are `00 00 01 20`, which is `0x20010000` read little-endian; word 1 is `39 00 00 00`, `0x39`, an odd address (Thumb) and also the file's entry point. The program that runs on these two machines produced `a5` when it sent `0xA5` through its loopback: the SPI driver below works on both an 8-bit and a 64-bit processor, compiled from one source.

## 20.7 SPI and I²C: two protocols, written once

Most chips a microcontroller talks to speak one of two serial protocols. **SPI** has four wires: a clock, data out (MOSI), data in (MISO), and a chip select. It is fast and simple: the master clocks, and for each clock pulse one bit goes out and one comes in. **I²C** has two wires, clock (SCL) and data (SDA), shared by many chips, each with a 7-bit **address**; every byte is answered by an **acknowledge** bit from the receiver. Their waveforms, for one byte:

```text
  SPI mode 0 (clock idles low; the device samples MOSI on the rising edge)
            ____          ____          ____                       cs  : low = selected
  SCK  ____|    |________|    |________|    |____ ...
  MOSI ==< D7 >=======< D6 >=======< D5 >========                  the master changes the data while SCK is low
  MISO ==< d7 >=======< d6 >=======< d5 >========                  the device's bit is valid while SCK is high

  I2C: START, a byte (address and direction), the device's ACK, STOP
  SDA  ---+     +---+---+---+---+---+---+---+---+     +---------  START: SDA falls while SCL is high
          |_____|  A6  A5  A4  A3  A2  A1  A0 R/W|_ACK_|            STOP : SDA rises while SCL is high
  SCL  ------+  +-+ +-+ +-+ +-+ +-+ +-+ +-+ +-+ +-+ +------        ACK  : the DEVICE pulls SDA low on the 9th clock
              |__| |_| |_| |_| |_| |_| |_| |_| |_| |_|
```

A driver is, at bottom, *a recipe for setting pins in order*, so it can be written without knowing what a pin is. The drivers of `bus.zig` take a `Pins` type that says how to set and read the wires, and the same code compiles for any chip family:

{{snippet: src/bus.zig pub fn transfer | <    }; zig}}

{{snippet: src/bus.zig /// Send a byte, most significant bit first | <        /// Receive a byte zig}}

The point of the structure is **testing**. On a microcontroller `Pins` would write the GPIO registers; in the tests it is a *simulation* of the bus and of a chip on it: a serial flash that answers command `0x9F` with its identifier (`EF 40 18`, a Winbond W25Q128's), and an EEPROM on I²C that follows START, STOP, address and acknowledge. The I²C simulation is open-drain, as the real bus is: the line is high only if *nobody* pulls it low, which is how the master sees an acknowledge. The tests run on the host in milliseconds:

{{run: zig test src/bus_test.zig 2>&1 | tail -1}}

They check, among other things, that a byte sent through a loopback comes back for all 256 values, that a flash with chip select high ignores the clock, that **a byte on I²C costs nine clock pulses**, that bytes written with a pointer byte can be read back with a **repeated start**, and that a chip at another address is not acknowledged.

**What this does not show.** The simulated chips are my reading of the protocols, written for this chapter: they prove the driver is consistent with *my understanding* and with itself, not that it works on a real device. Real chips stretch the clock, need setup and hold times that the empty `delay()` hides, and have quirks the simulation does not. I did not fetch an I²C or SPI specification or a flash data sheet; the waveforms above are the standard description, and the first time the driver runs on a real wire is the first time these claims are tested. That is an honest limit, not an excuse: testing against a model catches the logic errors early and costs nothing.

## 20.8 Debugging an embedded program

There is no `printf` unless you build one: output is the UART, an LED, or a debugger. The debugger approach works on the machine this chapter ran under QEMU, because QEMU offers a **GDB stub**: a port on which a debugger can connect and control the CPU. With `-S` the machine starts *stopped*, before its first instruction, and `-gdb tcp::19701` opens the port; LLDB (which the chapter's `debug.sh` drives) connects with `gdb-remote`. One session, with the output filtered to the lines that matter:

{{run: ./debug.sh}}

1. **The machine does not start in our code.** The first instruction is at `0x1000`: QEMU's boot ROM, a handful of instructions that load the hart id into `a0`, the device-tree address into `a1`, and jump to `0x80000000`. That is the *processor's* reset vector at work, before the program exists.
2. **Our first instruction runs with `sp = 0`.** The stack pointer is zero and `a0` is the hart id (also zero): evidence for section 20.2's claim that `_start` cannot be a Zig function.
3. **`counter` is 41 at `main`**, before the program has changed it: the `.data` initial value arrived. (LLDB has no Zig expression evaluator, so the address of `fw_rv.counter` comes from the symbol table and the read is a plain memory read. It is the one place where debugging Zig on this machine is rougher than debugging C.)

On real hardware the same role belongs to a **JTAG or SWD probe** plus a debug server (OpenOCD, for example); those need hardware and are not run here. The skills carry over: breakpoint at the entry, read the registers, read memory by address, and check the *startup* before checking your program.

## 20.9 Exercises

Solutions are in [`exercises/solutions/ch20/`](../../exercises/solutions/ch20/) and `check_ch20.py` re-runs every one.

**Guided exercise 1: where does everything live?** For the RISC-V firmware, list every variable of `fw_rv.zig` with its section, size and address (`llvm-size -A`, `llvm-nm -S -n`). Where is the stack? Then do the same for the AVR firmware: how many of the chip's 2,048 bytes of RAM does the program use before the stack, and why is the number not just the size of `greeting`?

**Guided exercise 2: what does `.bss` need?** Run `fw-rv64` and `fw-rv64-nobss` and explain the difference in the `bss:` line. Why is the bug invisible on QEMU without `dirtyBss`? What else would break if the `.data` copy were missing from the AVR startup?

**Guided exercise 3: SPI mode 3.** Mode 3 has the clock *idle high* and changes the data on the *falling* edge. Write `SpiMode3` (from the mode-0 driver) and test it with a recorder that checks the first clock edge is a falling one, that the clock ends high, and that the device sampled the right byte.

**Guided exercise 4: a different blink.** Change the AVR firmware to blink 250 ms on, 750 ms off, twice, then stop. Check the timestamps from simavr.

**Guided exercise 5: what does a pool cost?** Predict how many bytes of a 256-byte `FixedBufferAllocator` are used after (a) 10 words then 100 bytes, (b) 101 bytes then 10 words. Test on the host. Why do the two orders differ?

**Guided exercise 6: look at `.bss` in the debugger.** Using `debug.sh` as the model, stop `fw-rv64-nobss` at `main` and read the first two words of `fw_rv.table`. What do you expect? What does the control firmware's counterpart print?

**Independent challenge: a thermometer.** A TMP102-style sensor sits at I²C address `0x48`. Write the pointer byte `0x00` to select the temperature register, then read two bytes. The register is a 12-bit two's-complement number left-justified in 16 bits, in units of 1/16 °C. Write `readTemperature(i2c)` returning sixteenths of a degree, test it on the simulated chip with +25.0625 °C and −5.5 °C, and make a missing sensor an *error*, not a zero.

**Documentation exercise.** Find, in the ATmega328P data sheet, the equation that gives the baud-rate register value, and compute the register values for 9600 and 19200 baud at 16 MHz. Verify by experiment that the second value makes the same line take half as long on the wire.

## 20.10 Summary

- An embedded program is the whole software of a machine with kilobytes of memory. Its first job is **startup**: a stack, `.data` copied from where it is stored, `.bss` zeroed, then `main`.
- Three processors, three startups: RISC-V and AVR need a few instructions of assembly (no stack yet; the flash read), the Cortex-M3's hardware loads the stack pointer and the entry address from a table, so its startup is plain Zig.
- A **linker script** is the machine's map: sections placed in regions, `AT >` giving a section a *load* address apart from its *run* address, symbols for the startup loops. The **stack is in no section**.
- **Memory is the budget**: no general heap, a fixed pool where needed (and a refusal is an error value), constants that cost RAM on a Harvard machine, and a size report (`llvm-size`) as a habit.
- **Peripherals** are registers: UART (wait for ready, write), GPIO (direction, level), timer (a prescaled counter and a flag). The data sheet's formulas can be checked by experiment.
- A **driver written against a `Pins` type** compiles for every target and tests on the host against a simulated chip; the test shows the logic, not the electrical truth.
- One `build.zig` builds one source for several processors; each target's *features* and *entry symbol* are part of the build, and anything that could not run is stated as not run.
- Debug by **starting the machine stopped**, reading the registers at the first instruction, and checking the startup before the program.

**Carry forward.** `rv.zig`, `avr.zig`, `bus.zig` and the startup files are the library Chapter 18 (interrupts) extends: the timer here is *polled*, and the next step is to let it interrupt. Chapter 17 (a bootloader) is the same startup problem on x86; Chapter 26 (security) returns to why a firmware image is a trust boundary; Chapter 28 (performance) uses the size and cycle counts of this chapter's habit of measuring.
