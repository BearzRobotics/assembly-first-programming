# Chapter 19 — Communicating with Hardware

<!-- diagrams: 7 -->

**Prerequisites:** [Book 1, Chapter 27 (BIOS)](../../../book_001/chapters/27-bios/README.md) and [Chapter 29 (Arduino)](../../../book_001/chapters/29-arduino/README.md) (a program that touches registers with no operating system), [Book 2, Chapter 15 (ELF)](../../../book_002/chapters/15-elf-internals/README.md) (what the linker script below arranges), and in this book Chapters 2 (the operating-system interface), 3 (Zig) and 6 (virtual memory: why a *physical* address matters in section 19.8). Chapters 16 to 18 (boot, a bootloader, interrupts) are the other half of this story; this chapter takes only as much of them as it needs to run code in ring 0 and leaves interrupts to Chapter 18.

**By the end of this chapter you can:**
- Say which of the three ways a processor reaches a device (**port I/O**, **memory-mapped I/O**, **PCI configuration space**) a given device uses, and write the Zig that does it.
- Run a freestanding Zig program as the *whole* software of a QEMU machine, and say exactly which few instructions Zig could not express and why.
- Enumerate the devices on a PCI bus, **size and decode their BARs**, and check your list against what the machine says it contains.
- Drive a device you have never seen from its **documentation alone**: identify it, test that it is alive, run its computation, make it **DMA** into your memory, and explain what stopped it until you turned **bus mastering** on.
- Explain what `volatile` is for by reading the machine code with and without it, and say what it does **not** do.
- Say what an ordinary Linux process is allowed to do to hardware (and run the experiment), instead of guessing.

Everything so far in this book ran *on top of* an operating system: a program asks the kernel, the kernel talks to the machine. This chapter removes the kernel and looks at the other side of the request. A **device** is a circuit with registers. Software communicates with it by reading and writing those registers, and the whole subject is how the processor *addresses* them, in what order the reads and writes may happen, and what the device may do on its own (move data in memory) while the processor is looking elsewhere.

> **How this chapter was checked.** The guests run under **QEMU 10.2.1** (TCG, the machine `pc` with SeaBIOS, the CPU model `qemu64`), headless, and `make test` compares their serial output with files in `expected/` and the PCI list with what QEMU's own monitor says. The device documentation is QEMU's, fetched on 2026-11-17: those pages describe QEMU 11.1.90, this machine has 10.2.1, so every register used was also **verified by experiment** and the text says what the experiment showed. Addresses the firmware assigned (section 19.6) belong to this QEMU and SeaBIOS: a different version may choose others and the test will say so. Nothing here ran on real hardware; the host tools (`pcilist`, `ioprobe`) ran on this machine as an ordinary user, and their output is machine-specific, so it is described, not pinned.

## 19.1 Three ways to reach a device

A program on a PC can reach a device in three ways, and a given device may offer more than one.

```text
          processor
             |
   +---------+-----------------------------+
   |         |                             |
   | load/store to an address     IN / OUT to a port number    (indirectly, through two ports)
   v         v                             v                    v
 +--------------------+            +----------------+    +--------------------------+
 | MEMORY ADDRESS     |            | I/O PORT SPACE |    | PCI CONFIGURATION SPACE  |
 | SPACE (up to 2^N)  |            | 65,536 ports   |    | 256 bytes per function   |
 |  RAM               |            |  0x3F8 serial  |    |  vendor, device, class   |
 |  device registers  |            |  0x40  timer   |    |  BARs: where the device  |
 |  (MMIO)            |            |  0xCF8 / 0xCFC |    |  wants to live           |
 +--------------------+            +----------------+    +--------------------------+
   same instructions as RAM,         x86 only; its own       reached through ports
   but the bytes are not memory      instructions            0xCF8 (address) and 0xCFC (data)
```

- **Memory-mapped I/O** (MMIO): the device's registers appear at addresses in the ordinary address space. A load or store to such an address is not a memory access: the memory system hands it to the device. Every architecture has this; on ARM and RISC-V it is the *only* way (Chapter 20).
- **Port-mapped I/O**: x86 has a second, separate address space of 65,536 **ports**, reached with the instructions `IN` and `OUT`. It is old (the serial port, the timer chip, the keyboard controller) and small; new devices use MMIO.
- **PCI configuration space**: every PCI device has a 256-byte (PCI Express: 4,096-byte) block of *self-description*: who made it, what kind of device it is, and where in the address space it wants its registers placed. On a PC it is reached through two ports, as section 19.5 shows.

A fourth thing, **DMA** (direct memory access), is not a way for the processor to reach a device but a way for the *device* to reach memory. Section 19.8 treats it.

## 19.2 The lab: a machine we can break, and a program that is all of its software

To run code with no operating system, you need a machine that will start it. QEMU's `-kernel` option does this for x86: it loads an ELF file that begins with a **multiboot header** (three 32-bit numbers: a magic, flags, and a checksum that makes the three sum to zero), puts the processor in 32-bit protected mode with paging and interrupts off, and jumps to the ELF's entry point. Chapters 16 and 17 build the boot path that real machines use; here this documented loader is the cheapest way into ring 0, and is the reason the guests are 32-bit.

```text
  QEMU (the "hardware")              the guest: one ELF file, built by `zig build`
  +----------------------+           +---------------------------------------+
  | SeaBIOS: sets up PCI |           | 0x100000  .multiboot  1BADB002 0 sum  |
  | multiboot loader  ---+---------->| (1 MiB)   .text      _start: set ESP, |
  |                      |  jumps to |           .rodata     call kmain      |
  | devices: UART, PIT,  |  _start   |           .data/.bss  kernel_stack    |
  | EDU, PCI test device |           +---------------------------------------+
  +----------------------+                 |  prints through the serial port (I/O port 0x3F8)
        ^                                  |  leaves through the exit device   (I/O port 0xF4)
        +----------------------------------+
```

The entry code is this, in full:

<!-- listing: src/start.zig:1-30 -->
```zig
//! Entry for every guest of this chapter: the multiboot header, a stack, and the five instructions Zig cannot express.
//! QEMU's -kernel option loads a multiboot ELF at 1 MiB and jumps to _start in 32-bit protected mode, paging off, interrupts off.
const MAGIC: u32 = 0x1BADB002;
const FLAGS: u32 = 0;

export const multiboot_header: [3]u32 align(4) linksection(".multiboot") = .{ MAGIC, FLAGS, 0 -% (MAGIC +% FLAGS) };

export var kernel_stack: [16384]u8 align(16) = undefined;

// Assembly, and why: at the first instruction there is no stack, and a function cannot set up its own.
comptime {
    asm (
        \\.section .text
        \\.global _start
        \\_start:
        \\    lea kernel_stack + 16384, %esp
        \\    call kmain
        \\1:  hlt
        \\    jmp 1b
    );
}

export fn kmain() callconv(.c) void {
    @import("root").main();
}
```

Zig cannot write these lines, and it is worth being exact about why. At `_start` there is **no stack**: the stack pointer holds whatever the loader left. A Zig function needs a stack the moment it starts (even to save the return address), so something that is not a Zig function must set the stack pointer first. That is why the entry is four instructions of assembly (`lea` to load the stack pointer, `call`, then `hlt` and `jmp` as the safety net if `kmain` ever returns). Everything after `kmain` is ordinary Zig. The multiboot header is not code: it is three constants placed by `linksection` at the start of the file, and the linker script puts that section first:

{{listing: link.ld}}

### 19.2.1 The first failure: the compiler used a register the processor had switched off

The first version of this guest built and loaded, printed `guest edu: up`, and then QEMU quit with exit status 0, which for these guests means *something went wrong* (a guest that finishes leaves through the exit device and QEMU's status is then odd, as section 19.3 explains). QEMU's tracing option `-d int` says what happened: an **invalid-opcode exception** (vector 6). The instruction was `movd %eax, %xmm1`: the compiler, free to use any instruction the default x86 target has, used an **SSE** register to build a 64-bit value, and on a processor that has just been reset SSE is *off* until the operating system sets two bits in `CR4`. The fix is a build option, not code: the guests are built with the SSE and MMX features removed and software floating point added.

<!-- listing: build.zig:8-15 -->
```zig
    // The compiler must not use the SSE registers: they are switched off until the code that runs first (ours) switches them on.
    const guest_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86,
        .os_tag = .freestanding,
        .abi = .none,
        .cpu_features_sub = std.Target.x86.featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 }),
        .cpu_features_add = std.Target.x86.featureSet(&.{.soft_float}),
    });
```

The same program built *without* that restriction is kept as `edu_sse.elf` so the failure can be seen on demand; `make test` runs it as a control and checks that it stops with vector 6 at an instruction that names an `xmm` register. Any kernel, bootloader or firmware written in a compiled language meets this once; it is much easier to meet it here than at the end of a project.

## 19.3 Port I/O

`IN` and `OUT` take a port number (in `DX`) and a value (in `AL`, `AX` or `EAX`, by width). Zig has no builtin for them, so each is one line of inline assembly; there is no other assembly in the chapter's library, except the three one-instruction readers of section 19.3 (`rdmsr`, `cpuid`, `CR0`):

<!-- listing: src/hw.zig:4-43 -->
```zig
// ---- port I/O: the IN and OUT instructions (Zig has no builtin for them: inline assembly, one instruction each) ----
pub inline fn outb(port: u16, v: u8) void {
    asm volatile ("outb %[v], %[p]"
        :
        : [v] "{al}" (v),
          [p] "{dx}" (port),
    );
}
pub inline fn inb(port: u16) u8 {
    return asm volatile ("inb %[p], %[r]"
        : [r] "={al}" (-> u8),
        : [p] "{dx}" (port),
    );
}
pub inline fn outw(port: u16, v: u16) void {
    asm volatile ("outw %[v], %[p]"
        :
        : [v] "{ax}" (v),
          [p] "{dx}" (port),
    );
}
pub inline fn inw(port: u16) u16 {
    return asm volatile ("inw %[p], %[r]"
        : [r] "={ax}" (-> u16),
        : [p] "{dx}" (port),
    );
}
pub inline fn outl(port: u16, v: u32) void {
    asm volatile ("outl %[v], %[p]"
        :
        : [v] "{eax}" (v),
          [p] "{dx}" (port),
    );
}
pub inline fn inl(port: u16) u32 {
    return asm volatile ("inl %[p], %[r]"
        : [r] "={eax}" (-> u32),
        : [p] "{dx}" (port),
    );
}
```

The first device to talk to is the **serial port** (an 8250/16550-style UART, "COM1", ports `0x3F8` to `0x3FF`). It has eight registers at consecutive ports; the ones used are:

| port | read | write |
|---|---|---|
| `0x3F8` | received byte | byte to send |
| `0x3F9` | interrupt enable | interrupt enable (all off here) |
| `0x3FA` | interrupt id | FIFO control |
| `0x3FB` | line control | line control: bits 0-1 = word length (3 = 8 bits), bit 7 = DLAB |
| `0x3FD` | line status: **bit 5 = transmitter ready** | |

With **DLAB** (bit 7 of line control) set, ports `0x3F8` and `0x3F9` are the two halves of the baud-rate divisor instead. The driver is eight lines plus one rule of every device driver: **wait until the device says it is ready before you hand it something**.

<!-- listing: src/hw.zig:65-80 -->
```zig
const COM1: u16 = 0x3F8;
pub fn serialInit() void {
    outb(COM1 + 1, 0x00); // no interrupts
    outb(COM1 + 3, 0x80); // DLAB on: the next two registers are the divisor
    outb(COM1 + 0, 0x01); // divisor 1 = 115200 baud
    outb(COM1 + 1, 0x00);
    outb(COM1 + 3, 0x03); // 8 bits, no parity, one stop bit; DLAB off
    outb(COM1 + 2, 0xC7); // FIFO on
}
pub fn putc(c: u8) void {
    while (inb(COM1 + 5) & 0x20 == 0) {} // line status register, bit 5: transmit holding register empty
    outb(COM1, c);
}
pub fn puts(s: []const u8) void {
    for (s) |c| putc(c);
}
```

QEMU does not care about the divisor (the "wire" is a file or a pipe), but real hardware does, and a driver that works only on the emulator is a driver that has not been written yet. The register map above is from the 16550 data sheet; **I did not fetch it** this session, and the only verification here is that the output arrives.

The first guest reads three more port-mapped devices, and two processor registers:

<!-- listing: src/g_ports.zig:7-33 -->
```zig
pub fn main() void {
    hw.serialInit();
    hw.puts("guest ports: up\n");

    // fw_cfg: selector register 0x510 (16 bits), data register 0x511 (8 bits). Item 0 is the signature.
    hw.outw(0x510, 0x0000);
    var sig: [4]u8 = undefined;
    for (&sig) |*b| b.* = hw.inb(0x511);
    hw.print("fw_cfg signature: {s}\n", .{sig});

    // The PIT (8254), channel 0: program a free-running counter, latch it twice, the counter counts down.
    hw.outb(0x43, 0x34); // channel 0, access lobyte/hibyte, mode 2 (rate generator), binary
    hw.outb(0x40, 0xFF);
    hw.outb(0x40, 0xFF); // reload value 0xFFFF
    const first = latchPit();
    var spin: u32 = 0;
    while (spin < 2000) : (spin += 1) asm volatile ("pause");
    const second = latchPit();
    hw.print("PIT: second read is lower than the first: {s}\n", .{if (second < first) "yes" else "no"});

    const vendor = hw.cpuidVendor();
    hw.print("cpuid vendor: {s}\n", .{vendor});
    hw.print("cr0: {x:0>8}\n", .{hw.readCr0()});
    hw.print("IA32_APIC_BASE (MSR 0x1B): {x:0>16}\n", .{hw.readMsr(0x1B)});
    hw.puts("guest ports: done\n");
    hw.exit(0);
}
```

- **fw_cfg** is QEMU's firmware-configuration device: selector at `0x510` (16 bits), data at `0x511`. Item 0 is a signature. Its documentation page ([QEMU: fw_cfg](https://www.qemu.org/docs/master/specs/fw_cfg.html)) says the bytes spell `QEMU`.
- The **PIT** (programmable interval timer, 8254, ports `0x40` to `0x43`) counts down at a fixed rate. The guest programs channel 0 as a free-running counter, **latches** it twice and checks the second value is smaller. It prints only *that*: how far the count fell depends on the machine's speed, so the number is not pinned.
- **`rdmsr`** reads a **model-specific register**. MSR `0x1B` is `IA32_APIC_BASE`: its bit 8 says this is the bootstrap processor and bit 11 that the interrupt controller is enabled, with the controller's address in the upper bits. The value `0xFEE00900` is the architectural default.
- **`cpuid`** with `EAX = 0` returns a vendor string in `EBX`, `EDX`, `ECX` (that order, which is why the guest copies them in that order). QEMU's `qemu64` model says `AuthenticAMD`.
- **`CR0`** is the processor's control register: bit 0 (`PE`) says protected mode is on, bit 4 (`ET`) is a historical flag. `0x11` is what the multiboot loader leaves.

<!-- expect: python3 qrun.py ports --raw => IA32_APIC_BASE (MSR 0x1B): 00000000fee00900 -->

<!-- run: python3 qrun.py ports -->
```console
$ python3 qrun.py ports
guest ports: up
fw_cfg signature: QEMU
PIT: second read is lower than the first: yes
cpuid vendor: AuthenticAMD
cr0: 00000011
IA32_APIC_BASE (MSR 0x1B): 00000000fee00900
guest ports: done
[qemu exit status 1: the guest left through the exit device with code 0]
```

The last line is not the guest's: `qrun.py` prints it. The guests leave through the **isa-debug-exit** device (`-device isa-debug-exit,iobase=0xf4,iosize=0x04`): writing a byte to port `0xF4` makes QEMU exit with status `(byte << 1) | 1`. So a guest that exits with 0 makes QEMU exit with status 1, and an exit status of 0 can only mean the guest never got there. That is how the test tells *finished* from *crashed*.

> **Look it up.** The instructions are in Intel's *Software Developer's Manual*, volume 2, entries `IN`, `OUT`, `RDMSR`, `CPUID` (cached: [`reference/manuals/vendor/intel-sdm.pdf`](../../../reference/manuals/vendor/intel-sdm.pdf)); `IA32_APIC_BASE` is in the MSR tables of volume 4 and described in volume 3. Verify one yourself: change the guest's `readMsr(0x1B)` to another MSR and read the table for what the number means.

## 19.4 Memory-mapped I/O, `volatile`, and barriers

MMIO looks like memory and is not. Reading a status register can *clear* it; writing one can *start* something; two reads of the same address can return different values with no write between; two writes to different registers must not be swapped. A compiler that treats these as memory will delete, merge and reorder them. The tool is the **volatile** pointer, which tells the compiler that every access it sees in the source must happen, in order. Here are two waiting loops that differ in one word:

{{listing: src/voldemo.zig}}

and what the compiler (Zig 0.17.1, `ReleaseSmall`, 32-bit x86) makes of them:

<!-- run: ./show_vol.sh -->
```console
$ ./show_vol.sh
wait_plain:
    pushl	%ebp
    movl	%esp, %ebp
    movl	0x8(%ebp), %eax
    testb	$0x1, (%eax)
    jne	0x1c <wait_plain+0xd>
    popl	%ebp
    retl
    jmp	0x1c <wait_plain+0xd>
wait_volatile:
    pushl	%ebp
    movl	%esp, %ebp
    movl	0x8(%ebp), %eax
    movl	(%eax), %ecx
    testb	$0x1, %cl
    jne	0x6 <wait_volatile+0x6>
    popl	%ebp
    retl
```

`wait_plain` reads the status word **once**, and if the bit was set, jumps to itself **forever**: the compiler is entitled to assume that nothing but this function changes `*status`, so reading it again would be pointless. `wait_volatile` loads it on every pass. A device changes the word, the compiler cannot know it, and `volatile` is how you tell it. (The first loop would hang forever *only if* the bit were set at the first read; whether it is depends on timing, so the guests do not try to demonstrate the hang. The machine code is the evidence.)

Three things `volatile` is **not**:

- It is not **atomic**. A 64-bit register read through two 32-bit loads can tear. Registers have widths and the documentation says which accesses are allowed (section 19.7 quotes one rule).
- It does not order accesses **against other memory**. Two volatile accesses stay in order relative to *each other*; the compiler may still move a plain store across a volatile one. That is what the **compiler barrier** is for: `asm volatile ("" ::: .{ .memory = true })` (Zig 0.17.1 spells the clobber list as a struct) forbids moving any memory access across it. The DMA code of section 19.8 needs it: three registers must be written before the fourth, which starts the transfer.
- It does not stop the **processor** reordering. On x86 stores are not reordered with other stores and loads are not reordered with other loads, so the compiler barrier is enough here; on ARM and RISC-V a real **fence** instruction is needed (Chapter 20 uses RISC-V's). Zig 0.17.1 has no `@fence`: the barrier you want is an atomic operation with the right ordering or one line of inline assembly. A third spelling, `@atomicLoad(.monotonic)`, also loads on every pass, as exercise 6 shows, but it says "atomic", not "device register", and the next reader will be confused.

The module's MMIO helpers are short:

<!-- listing: src/hw.zig:45-62 -->
```zig
// ---- memory-mapped I/O: ordinary loads and stores, but through a pointer the compiler may not optimize away ----
pub inline fn read32(addr: usize) u32 {
    const p: *volatile u32 = @ptrFromInt(addr);
    return p.*;
}
pub inline fn write32(addr: usize, v: u32) void {
    const p: *volatile u32 = @ptrFromInt(addr);
    p.* = v;
}
pub inline fn read8(addr: usize) u8 {
    const p: *volatile u8 = @ptrFromInt(addr);
    return p.*;
}

/// A compiler barrier: nothing is moved across it. (On x86 the processor itself keeps stores in order; see section 19.8.)
pub inline fn compilerBarrier() void {
    asm volatile ("" ::: .{ .memory = true });
}
```

## 19.5 PCI: finding out what is there

On a PC the devices a machine really has (storage, network, graphics, USB) hang off the **PCI** bus. PCI solves the problem this chapter began with: *how does software find the devices?* Each function (a device may have up to eight) has a **configuration space**, and its first bytes are standardized:

```text
   offset   +-----------+-----------+-----------+-----------+
   0x00     | vendor id (16)        | device id (16)        |   0xFFFF vendor = nothing here
   0x04     | command (16)          | status (16)           |   command: bit0 I/O, bit1 memory, bit2 bus master
   0x08     | rev id    | prog if   | subclass  | class     |   what KIND of device: 0x0601 = ISA bridge
   0x0C     | cache ln  | latency   | header    | BIST      |   header type bit 7: multifunction
   0x10     | BAR0                                          |   six BARs: where the device wants its registers
   0x14     | BAR1                                          |   (header type 0)
   0x18     | BAR2 ... BAR5 at 0x1C, 0x20, 0x24             |
   0x2C     | subsystem vendor (16) | subsystem id (16)     |
   0x3C     | interrupt line        | interrupt pin ...     |
            +-----------------------------------------------+
```

On x86 the processor reaches this space through **configuration mechanism #1**: write a 32-bit address to port `0xCF8`, then read or write the data at port `0xCFC`. The address has the *enable* bit (bit 31), the bus (bits 23:16), the device (15:11), the function (10:8) and the dword offset (7:2):

```text
    the 32-bit value written to port 0xCF8
    +--------+----------+----------+--------+----------+-----------+------+
    | 31     | 30..24   | 23..16   | 15..11 | 10..8    | 7..2      | 1..0 |
    | enable | reserved | bus      | device | function | dword     | 00   |
    |   1    |    0     | 0..255   | 0..31  | 0..7     | offset/4  |      |
    +--------+----------+----------+--------+----------+-----------+------+
    example: bus 0, device 0x1F, function 3, offset 0x10  ->  0x8000FB10
```

The arithmetic is pure arithmetic, so it lives in the module that needs no hardware, together with its unit tests, and runs on the host:

<!-- listing: src/pcidecode.zig:4-7 -->
```zig
/// Configuration mechanism #1: write this to I/O port 0xCF8, then read or write the data at port 0xCFC.
pub fn configAddress(bus: u8, dev: u5, func: u3, offset: u8) u32 {
    return 0x8000_0000 | @as(u32, bus) << 16 | @as(u32, dev) << 11 | @as(u32, func) << 8 | (offset & 0xFC);
}
```

<!-- run: zig test src/pcidecode.zig 2>&1 | tail -1 -->
```console
$ zig test src/pcidecode.zig 2>&1 | tail -1
All 6 tests passed.
```

A scan is then a loop: for each of 32 devices on bus 0, read the vendor id of function 0; `0xFFFF` means nobody answered; if the header type has bit 7 set, the device has eight functions, so look at all of them.

<!-- listing: src/pci.zig:22-37 -->
```zig
/// Visit every function of every device on bus 0 (a function that answers 0xFFFF in the vendor field is absent).
pub fn scanBus0(comptime visit: fn (Location, Id) void) void {
    var dev: u6 = 0;
    while (dev < 32) : (dev += 1) {
        const d: u5 = @intCast(dev);
        if (idOf(.{ .bus = 0, .dev = d, .func = 0 }).vendor == 0xFFFF) continue;
        const header_type: u8 = @truncate(read32(0, d, 0, 0x0C) >> 16);
        const functions: u8 = if (header_type & 0x80 != 0) 8 else 1; // bit 7 of the header type: a multifunction device
        var f: u8 = 0;
        while (f < functions) : (f += 1) {
            const loc = Location{ .bus = 0, .dev = d, .func = @intCast(f) };
            const id = idOf(loc);
            if (id.vendor != 0xFFFF) visit(loc, id);
        }
    }
}
```

The second guest does this and prints what it found. The machine it runs on is `-machine pc` plus three devices added on the command line (`edu`, `pci-testdev` and `virtio-rng-pci`):

<!-- run: python3 qrun.py pci --info-pci -->
```console
$ python3 qrun.py pci --info-pci
guest pci: up
00:00.0 8086:1237 class 0600 (host bridge)
00:01.0 8086:7000 class 0601 (ISA bridge)
00:01.1 8086:7010 class 0101 (IDE controller)
00:01.3 8086:7113 class 0680 (other bridge)
00:02.0 1234:11e8 class 00ff (unassigned class)
00:03.0 1b36:0005 class 00ff (unassigned class)
00:04.0 1af4:1005 class 00ff (unassigned class)
1234:11e8 command 0103
  BAR0 memory 32-bit base fe800000 size 100000
1b36:0005 command 0103
  BAR0 memory 32-bit base fe900000 size 1000
  BAR1 io 32-bit base c000 size 100
  BAR2 memory 64-bit prefetchable base fea00000 size 100000
1af4:1005 command 0103
  BAR0 io 32-bit base c100 size 20
  BAR1 memory 32-bit base fe901000 size 1000
  BAR4 memory 64-bit prefetchable base feb00000 size 4000
guest pci: done
QEMU's monitor (info pci):
  8086:1237
  8086:7000
  8086:7010
  8086:7113
  1234:11e8
  1b36:0005
  1af4:1005
```

Read the first seven lines. `8086` is Intel's vendor id, and the four Intel functions are the **chipset** of the emulated 1996 machine (the i440FX): a host bridge, and the PIIX3 south bridge with its three functions, which is why device `01` is listed three times with function numbers `0`, `1` and `3` (a *multifunction* device). Then come the three devices we added: `1234:11e8` (the EDU device), `1b36:0005` (QEMU's PCI test device) and `1af4:1005` (a virtio random-number generator). The **class** says what kind of thing each is: `0601` is an ISA bridge and `0101` an IDE controller; the three QEMU devices use class `00ff` ("does not fit any class"). The last lines are not the guest's: they are QEMU's own answer to `info pci` for the same machine, and `make test` compares the two lists in order. **That is the test of the scan: the machine and the program agree about what is on the bus.**

The same idea works on a real machine, as an ordinary user, through the kernel. Linux publishes every device's first 64 bytes of configuration space as a file; `pcilist` reads them:

<!-- listing: src/pcilist.zig:27-40 -->
```zig
    for (names.items) |name| {
        var path_buf: [128]u8 = undefined;
        const path = try std.fmt.bufPrint(&path_buf, "/sys/bus/pci/devices/{s}/config", .{name});
        var f = try std.Io.Dir.openFileAbsolute(io, path, .{});
        defer f.close(io);
        var hdr: [64]u8 = undefined;
        const n = try f.readPositionalAll(io, &hdr, 0);
        if (n < 64) continue;
        const vendor = std.mem.readInt(u16, hdr[0..2], .little);
        const device = std.mem.readInt(u16, hdr[2..4], .little);
        try w.interface.print("{s} {x:0>4}:{x:0>4} class {x:0>2}{x:0>2} ({s}) header {x:0>2}\n", .{
            name, vendor, device, hdr[0x0B], hdr[0x0A], pci.className(hdr[0x0B], hdr[0x0A]), hdr[0x0E] & 0x7F,
        });
    }
```

It lists the same devices as `lspci -n -D` (the test checks that, on whatever machine runs it), and it needs no privilege. The output belongs to this machine and is not shown.

## 19.6 BARs: where the device wants to live

A device's registers are not at fixed addresses. Each **BAR** (base address register) in the configuration space asks the firmware for a region of the address space, and the firmware answers by writing an address into it. To find out *how much* a device asks for, software uses a trick that works because the low bits of a BAR are hard-wired:

```text
   +---------------------------------------------------------------+
   | 1. save the BAR                         raw   = 0xFE800000    |
   | 2. write all ones                       BAR  <- 0xFFFFFFFF    |
   | 3. read it back: the bits the device    probe = 0xFFF00000    |
   |    does not implement read as zero                            |
   | 4. restore the saved value              BAR  <- 0xFE800000    |
   | 5. size = (invert implemented bits)+1   ~0xFFF00000 + 1       |
   |                                         = 0x00100000 = 1 MiB  |
   +---------------------------------------------------------------+
   low bits of a BAR:  bit 0 = 1  I/O BAR (address in bits 31:2)    bit 0 = 0  memory BAR
                       bits 2:1 = 10 : 64-bit BAR (the NEXT BAR register holds its upper half)
                       bit 3 : prefetchable
```

While it is probing, the device must not decode the temporary value (it would claim the whole address space for an instant), so the code switches memory and I/O decoding **off** in the command register first and puts it back after. The unit tests of the previous section cover the arithmetic for 32-bit, 64-bit and I/O BARs; the hardware side is:

<!-- listing: src/pci.zig:55-76 -->
```zig
/// Size one BAR the standard way: switch decoding off, write all ones, read back, restore, switch decoding on.
pub fn probeBar(l: Location, index: u3) struct { bar: decode.Bar, words: u2 } {
    const cmd = command(l);
    setCommand(l, cmd & ~@as(u16, 3));
    const off: u8 = 0x10 + 4 * @as(u8, index);
    const raw = read32(l.bus, l.dev, l.func, off);
    write32(l.bus, l.dev, l.func, off, 0xFFFF_FFFF);
    const probe = read32(l.bus, l.dev, l.func, off);
    write32(l.bus, l.dev, l.func, off, raw);
    var raw_hi: u32 = 0;
    var probe_hi: u32 = 0;
    var words: u2 = 1;
    if (raw & 1 == 0 and (raw >> 1) & 3 == 2 and index < 5) { // a 64-bit memory BAR uses the next BAR register for its upper half
        raw_hi = read32(l.bus, l.dev, l.func, off + 4);
        write32(l.bus, l.dev, l.func, off + 4, 0xFFFF_FFFF);
        probe_hi = read32(l.bus, l.dev, l.func, off + 4);
        write32(l.bus, l.dev, l.func, off + 4, raw_hi);
        words = 2;
    }
    setCommand(l, cmd);
    return .{ .bar = decode.decodeBar(raw, probe, raw_hi, probe_hi), .words = words };
}
```

The second guest prints this for every device that is not part of the chipset. The result (reading the earlier output again):

- `1234:11e8` (EDU): **BAR0 is 1 MiB of 32-bit memory**: registers, at an address SeaBIOS chose.
- `1b36:0005` (PCI test device): three BARs of three kinds: BAR0 is 4 KiB of memory, BAR1 is 256 bytes of **I/O port space**, and BAR2 is a 64-bit prefetchable memory region of 1 MiB (we asked for that size with `membar=0x100000`). The test device's documentation says "Guests must detect BAR types and act accordingly": this is what that means.
- `1af4:1005` (virtio-rng): BAR0 is 32 bytes of I/O, BAR1 is 4 KiB of memory, and **BAR4 is a 64-bit BAR**: the next register (BAR5) held its upper half and the scan skipped it.

Put on one map (SeaBIOS on QEMU 10.2.1; the test pins these numbers, and a different version may choose others):

```text
   physical memory (-m 64)                       I/O port space
   0x00000000 +--------------------+            0x0040  +-------------------------+ PIT
              | low memory, BIOS   |            0x03F8  | COM1 serial             |
   0x00100000 +--------------------+            0x0510  | fw_cfg selector / data  |
              | the guest image:   |            0x0CF8  | PCI address / data      |
              | .text .data .bss,  |            0xC000  | test device BAR1 (256 B)|
              | kernel_stack       |            0xC100  | virtio-rng BAR0 (32 B)  |
   0x04000000 +--------------------+            0xF4    | exit device             |
              |   (not RAM)        |                    +-------------------------+
   0xFE800000 | EDU BAR0, 1 MiB    |
   0xFE900000 | test device BAR0   |   one address space for RAM and for MMIO:
   0xFE901000 | virtio-rng BAR1    |   a load or a store to 0xFE800004 is a read or
   0xFEA00000 | test device BAR2   |   write of an EDU register, not of RAM
   0xFEB00000 | virtio-rng BAR4    |
              +--------------------+
```

A BAR of kind *I/O* is reached with `IN` and `OUT` at the address in it; a BAR of kind *memory* is reached with volatile loads and stores. One device may use both.

## 19.7 Driving a device from its documentation: EDU

The **EDU** device exists to be driven: it was written for a university course in which students write kernel drivers. It is a good lab because its documentation ([QEMU: EDU device](https://www.qemu.org/docs/master/specs/edu.html)) is short, complete, and checkable. Here is how to read such a page: take it **apart** into the questions every device must answer.

| question | EDU's answer (from the page) |
|---|---|
| how do I find it? | PCI id `1234:11e8`; **region 0**, 1 MiB of memory: "users are supposed to communicate with the card through this memory" |
| what access widths are allowed? | "Only size == 4 accesses are allowed for addresses < 0x80; size == 4 or size == 8 for the rest" |
| is it alive? | `0x00` (read-only): identification, `0xRRrr00ed` (major, minor version); `0x04` (read/write): "card liveness check": reads back the **bitwise inverse** of what was written |
| what can it do? | `0x08`: factorial: write a number, the device computes its factorial and "puts it back here", but "only after the factorial bit in the status register is cleared"; `0x20`: status, bit 0 = computing |
| DMA? | `0x80` source, `0x88` destination, `0x90` count, `0x98` command (bit 0 start, bit 1 direction, bit 2 interrupt); one 4096-byte buffer inside the device at offset `0x40000` |

and the third guest does exactly that, in that order:

<!-- listing: src/g_edu.zig:46-76 -->
```zig
pub fn main() void {
    hw.serialInit();
    hw.puts("guest edu: up\n");
    const loc = pci.find(0x1234, 0x11E8) orelse {
        hw.puts("no EDU device found\n");
        hw.exit(1);
    };
    const bar0 = pci.probeBar(loc, 0).bar;
    hw.print("BAR0: {s}, size {x}\n", .{ @tagName(bar0.kind), bar0.size });
    const base: usize = @intCast(bar0.base);

    hw.print("command register at start: {x:0>4}\n", .{pci.command(loc)});
    pci.setCommand(loc, pci.command(loc) | 0x2); // memory space enable: without it the BAR is not decoded
    hw.print("command register, memory space on: {x:0>4}\n", .{pci.command(loc)});

    hw.print("identification: {x:0>8}\n", .{hw.read32(base + ID)});

    hw.write32(base + LIVENESS, 0x1234_5678);
    hw.print("liveness: wrote 12345678, read {x:0>8}\n", .{hw.read32(base + LIVENESS)});

    hw.write32(base + FACTORIAL, 10);
    const done = wait(base, STATUS, 1);
    hw.print("factorial(10): {d} (computation finished: {s})\n", .{ hw.read32(base + FACTORIAL), if (done) "yes" else "no" });

    hw.print("DMA without bus mastering: round trip intact: {s}\n", .{if (roundTrip(base)) "yes" else "no"});
    pci.setCommand(loc, pci.command(loc) | 0x4); // bus master enable: now the device may read and write RAM
    hw.print("command register, bus master on: {x:0>4}\n", .{pci.command(loc)});
    hw.print("DMA with bus mastering: round trip intact: {s}\n", .{if (roundTrip(base)) "yes" else "no"});
    hw.puts("guest edu: done\n");
    hw.exit(0);
}
```

<!-- expect: python3 qrun.py edu --raw => identification: 010000ed -->
<!-- expect: python3 qrun.py edu --raw => factorial(10): 3628800 -->

<!-- run: python3 qrun.py edu -->
```console
$ python3 qrun.py edu
guest edu: up
BAR0: memory, size 100000
command register at start: 0103
command register, memory space on: 0103
identification: 010000ed
liveness: wrote 12345678, read edcba987
factorial(10): 3628800 (computation finished: yes)
DMA without bus mastering: round trip intact: no
command register, bus master on: 0107
DMA with bus mastering: round trip intact: yes
guest edu: done
[qemu exit status 1: the guest left through the exit device with code 0]
```

- **Identification** `010000ed`: major version 1, minor 0, and the `ed` of the name. The documentation says "in the form `0xRRrr00ed`": the experiment agrees.
- **Liveness**: it wrote `12345678` and read `edcba987`, the bitwise inverse. A driver's first act on a new device is exactly this kind of *"is anyone there"* test, because a wrong BAR or a disabled device usually reads back `ffffffff`.
- **Factorial**: `10! = 3,628,800`. The guest waited for the **computing** bit to clear before reading, because the page says the result is only valid after that. The wait is a loop around a *volatile* read (section 19.4): the device computes in the background and the processor has no way to know when it is done except by asking.
- **Command register**: `0x0103` at the start (I/O space and memory space on; SeaBIOS did that) and `0x0107` after the guest set bit 2. The guest first sets bit 1 again anyway, because *a driver must not assume what the firmware did*: it is a harmless write and an essential habit.

The wait loop has a bound (five million tries). A real driver waits for a device that may be broken, and a driver that cannot say *"the device did not answer"* hangs the machine.

## 19.8 DMA: when the device touches memory

Everything so far had the *processor* start every transfer. A **DMA** controller inverts that: the processor gives the device a *memory address* and a *count*, and the device reads or writes that memory itself, through the bus, without the processor executing a single instruction per byte.

```text
   1. processor fills buf in RAM                 2. processor programs the device
        +--------+                                     +----------------------------+
        |  CPU   |---- writes buf ---->  RAM           | DMA_SRC   = address of buf  |
        +--------+                                     | DMA_DST   = 0x40000 (device)|
                                                       | DMA_COUNT = 64              |
   3. processor writes the COMMAND register ("go")     | DMA_CMD   = 1  (start)      |
        +--------+     MMIO write      +--------+      +----------------------------+
        |  CPU   |-------------------->| device |
        +--------+                     +---+----+   4. the DEVICE reads RAM (bus master) and
                                           | reads        copies it into its own buffer
   5. processor polls DMA_CMD bit 0        v
      (volatile!) until the device    RAM [buf] --------> device buffer
      clears it
```

Three details decide whether DMA works:

1. **The address is a physical (bus) address.** The device does not use the processor's page tables. In these guests paging is off, so a program's addresses *are* physical addresses and `@intFromPtr(&buf)` is right. In an operating system, a driver must translate (Chapter 6). The EDU device additionally accepts only the low 28 bits (256 MiB) by default (its `dma_mask` option); the guests have 64 MiB.
2. **The registers must be written in the right order**: the command register last, because writing it starts the transfer. That is why the code has a compiler barrier before the last write.
3. **The device must be allowed to be a bus master.** Bit 2 of the PCI command register is **Bus Master Enable**. With it clear the device may answer the processor but may not originate memory accesses.

The guest runs the same round trip twice, RAM to the device's buffer and back, once with bus mastering off and once with it on:

<!-- listing: src/g_edu.zig:37-44 -->
```zig
fn roundTrip(base: usize) bool {
    for (&guest_buffer, 0..) |*b, i| b.* = @intCast(i * 3 + 1);
    if (!dma(base, @intFromPtr(&guest_buffer), DEVICE_BUFFER, 64, 0x1)) return false; // RAM -> device buffer
    @memset(&guest_buffer, 0);
    if (!dma(base, DEVICE_BUFFER, @intFromPtr(&guest_buffer), 64, 0x3)) return false; // device buffer -> RAM
    for (guest_buffer, 0..) |b, i| if (b != @as(u8, @intCast(i * 3 + 1))) return false;
    return true;
}
```

From the output of the previous section: **without** bus mastering the data does *not* come back (the transfer is silently dropped: the command register's start bit still clears, so a driver that only polls it believes the transfer finished), and **with** it the round trip is intact. This is the experiment that makes the documentation exercise below worth doing.

**Interrupts** are the other half of a real driver: instead of polling, the device raises an interrupt when it is done (the EDU can: bit 7 of the status register and bit 2 of the DMA command). Receiving one needs an interrupt descriptor table and a handler, which is Chapter 18; this chapter polls.

**IOMMUs** (not run here; from the documentation): a modern machine puts a translation unit between devices and memory, so a device's DMA goes through *its own* page tables and a buggy or hostile device can reach only what the operating system mapped for it. It is why `vfio` can hand a device to an unprivileged process safely, and why "I gave the device a physical address" is no longer the whole story on a server. QEMU has IOMMU models; this chapter does not use one.

## 19.9 What an ordinary process may do (and what it may not)

Every guest above ran in the most privileged ring, because it was the only software on the machine. A Linux process is not, and `ioprobe` asks the kernel four questions to find out how that feels:

<!-- listing: src/ioprobe.zig:13-26 -->
```zig
    // 1. ioperm(0x3f8, 8, 1): ask the kernel for access to the serial port's I/O ports.
    const r1 = linux.syscall3(.ioperm, 0x3f8, 8, 1);
    try out.print("ioperm(0x3f8, 8, 1): {s}\n", .{errName(r1)});

    // 2. iopl(3): ask for access to all I/O ports.
    const r2 = linux.syscall1(.iopl, 3);
    try out.print("iopl(3): {s}\n", .{errName(r2)});

    // 3. /dev/mem and /dev/port: raw physical memory and raw I/O ports.
    inline for (.{ "/dev/mem", "/dev/port" }) |path| {
        const r = linux.open(path, .{ .ACCMODE = .RDONLY }, 0);
        try out.print("open({s}, O_RDONLY): {s}\n", .{ path, errName(r) });
        if (linux.errno(r) == .SUCCESS) _ = linux.close(@intCast(r));
    }
```

Run as an ordinary user, on this machine (not pinned: the answers depend on who you are and how the kernel is configured):

```text
uid 1000
ioperm(0x3f8, 8, 1): EPERM (operation not permitted)
iopl(3): EPERM (operation not permitted)
open(/dev/mem, O_RDONLY): EACCES (permission denied)
open(/dev/port, O_RDONLY): EACCES (permission denied)
sysfs config of 0000:00:00.0: read 64 bytes of 256 requested
```

(That block is typed text, not a checked run: `make test` runs `ioprobe` and checks each line of it for an ordinary user, and skips the check for root.) The lessons are the restrictions themselves: only a process with the right **capability** may change which ports it can touch (`man 2 ioperm`, `man 2 iopl`); `/dev/mem` is the whole physical address space and even for root the kernel can restrict it (`man 4 mem`, the `STRICT_DEVMEM` option); and the one thing the kernel *does* give everybody, the 64-byte configuration header, is exactly what a program needs to **identify** hardware and not enough to **drive** it. The ways a program legitimately drives hardware are the ones the kernel designed: a **driver** inside the kernel; `/dev/uio*` and `vfio` for user-space drivers that the administrator has granted a device to (documentation only: not run here, they need root to set up); or **no kernel at all**, which is what this chapter did under QEMU.

## 19.10 Seeing what the machine is doing

A program that runs with no operating system has no debugger by default, and has very few ways to tell you it is wrong. The ones this chapter used:

- **A serial port** and an **exit device**: output and a status. `qrun.py` turns the first into a file and the second into the test's verdict.
- **`-d int`**: QEMU logs every exception the guest takes, with the instruction pointer. Section 19.2.1 found its SSE failure with it.
- **The monitor** (`-monitor`): a command interface into the *machine*, not the program. `info pci` printed the list the guest's own scan was checked against, `info registers` and `x/8xw ADDR` show the processor and memory of a halted guest.
- **`-s -S`**: a GDB server on port 1234, started stopped. [Book 1, Chapter 30](../../../book_001/chapters/30-riscv/README.md) used this for RISC-V; for x86 `gdb` connects the same way (`target remote :1234`). Not run here: the tests above cover the same ground without an interactive session.

## 19.11 Exercises

Solutions are in [`exercises/solutions/ch19/`](../../exercises/solutions/ch19/) and `check_ch19.py` re-runs every one. Each guest exercise runs in the chapter's machine (`python3 qrun.py` shows how; the solutions run their programs with the same options).

**Guided exercise 1: the machine you are on.** Run `pcilist` and `lspci -n -D` and show that they list the same devices. Which fields does `lspci` give that `pcilist` does not, and where in the 64-byte header would you find them?

**Guided exercise 2: predict, then run.** Before running `ioprobe`, write down what you expect for each of its five attempts and why. Run it. Where were you wrong?

**Guided exercise 3: a second port-mapped device.** The fw_cfg device's item 1 is its *interface revision*: four bytes, least significant first. Write a guest that reads it and prints it in hex. What does the value say about the device? (Read the page.)

**Guided exercise 4: BARs by hand.** Decode these three by hand, from the algorithm of section 19.6, then check with `decodeBar`: (a) raw `0xC001`, after all ones `0xFFFFFF01`; (b) a 64-bit BAR with raw `0xFEA0000C` / `0`, after all ones `0xFFF0000C` / `0xFFFFFFFF`; (c) raw `0xFEB00000`, after all ones `0xFFFFC000`. For each: kind, size, base.

**Guided exercise 5: how far does DMA reach?** The documentation promises a 4096-byte buffer. Predict what happens with 4096, 4097 and 5000 bytes, then write the guest that tests it. Does the device report an error?

**Guided exercise 6: three loops.** Add a third waiting loop that uses `@atomicLoad(u32, status, .monotonic)` to `voldemo.zig` and disassemble all three. Which read the status on every pass? Would you use the atomic one for a device register? Why not?

**Independent challenge: three unknown devices.** The machine is the chapter's `pci` guest started with three devices you are not told about (the solution directory has the options in `challenge-args.txt`, hidden). Run the scan. For each of the three new functions write down vendor and device id, class, and the BAR kinds and sizes. Then **identify** each device: say what it is, using the PCI id database (`/usr/share/misc/pci.ids`, the `lspci -nn` output format) and QEMU's `-device help`, and say what in the *BAR layout* supports your answer.

**Documentation exercise.** Find, in an official source on this machine, the definition of **bit 2 of the PCI command register**. (The Linux kernel's `pci_regs.h` is one; the PCI specification is another but is a members-only document and is not reproduced here.) Then verify, with the guest, that clearing it stops the EDU device's DMA, and say how you saw it.

## 19.12 Summary

- A processor reaches a device through **I/O ports** (x86: `IN`/`OUT`), through **memory-mapped registers** (volatile loads and stores), or, for self-description, through **PCI configuration space** (ports `0xCF8`/`0xCFC`).
- A freestanding Zig program needs a handful of instructions Zig cannot write: the stack setup at the entry point, and `IN`, `OUT`, `RDMSR`, `CPUID`, `CR0` access; each is one line of inline assembly, isolated in two files. It also needs a **build** that stops the compiler using instructions the processor has not enabled (SSE).
- PCI enumeration is a loop over vendor ids; **BAR sizing** is write-all-ones, read back, invert, add one, with decoding switched off while you do it.
- `volatile` makes each access happen; it does not make them atomic or order them against other memory. The machine code shows the difference.
- **DMA** needs a physical address, the right order of register writes, and **bus mastering enabled**; without the last, the transfer looks finished and moved nothing.
- A device is driven from its **documentation**: how to find it, access widths, an is-it-alive test, the register map, the ordering rule. Every claim in this chapter's EDU section was checked by experiment, and the one thing the page leaves out (what happens past 4096 bytes) was found by asking.
- An ordinary Linux process may *identify* devices (sysfs) but not *drive* them; the legitimate routes are a kernel driver, `uio`/`vfio`, or no kernel.

**Carry forward.** `hw.zig` and `pci.zig` are the small library Chapters 18 (interrupts), 20 (embedded: the same MMIO idea without PCI) and 17 (a bootloader's first serial output) build on; Chapter 11 (storage) meets DMA again as the way every disk controller moves data, and Chapter 26 (security) returns to why a device with bus-master rights is a trust boundary.
