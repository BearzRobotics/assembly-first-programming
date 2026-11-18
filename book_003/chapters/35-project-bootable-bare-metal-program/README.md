# Chapter 35 — Project 5: A Bootable Bare-Metal Program

<!-- diagrams: 5 -->

**Prerequisites:** [Chapter 16, Understanding the Boot Process](../16-understanding-the-boot-process/README.md), [Chapter 17, Building a Bootloader](../17-building-a-bootloader/README.md), [Chapter 18, Interrupts and Exceptions](../18-interrupts-and-exceptions/README.md) and [Chapter 19, Communicating with Hardware](../19-communicating-with-hardware/README.md). [Book 1, Chapter 27 (BIOS)](../../../book_001/chapters/27-bios/README.md) shows the same machine from assembly.

**By the end of this project you will have:**
- A kernel of your own that QEMU boots through a documented interface (Multiboot 1), and that prints a fixed, checkable transcript on the serial port.
- A kernel that **reads what the boot loader hands over** (the memory map), **tests memory**, **owns its descriptor tables**, **handles two kinds of exception**, and **turns paging on and handles a page fault by mapping the missing page**.
- An **acceptance test** that any implementation can be run against, the same one that judges the reference kernel in this chapter, and **controls**: kernels with one fault each that the test must reject.
- A written design note and a record of what you did *not* do.

This is the fifth capstone of the book. The earlier chapters taught one piece each; this one asks you to put the pieces together under a specification, test it with a program you did not write, and document it. **Work through the brief and the milestones first, and write your own kernel; the reference implementation (section 35.7) is there to compare with, not to copy.** The rest of the chapter describes the reference so that you can see one way through.

> **How this chapter was checked.** The kernels run under QEMU (`qemu-system-x86_64`, TCG emulation, the machine `pc` with the CPU model `qemu64`), headless: the output of the commands below is the real output, pinned by the prose test. Zig is 0.17.1. The 32-bit x86 target is used (the same one as [Chapter 19](../19-communicating-with-hardware/README.md)), because Multiboot 1 starts the kernel in 32-bit protected mode. Not tested: real hardware, KVM (it changes the memory map: section 35.9), another QEMU version, UEFI, 64-bit mode.

## 35.1 The brief

Build a **bootable bare-metal program** for a PC, to run under QEMU, that:

1. is started by QEMU's `-kernel` option, which loads a **Multiboot 1** kernel (a documented interface: [the Multiboot specification](https://www.gnu.org/software/grub/manual/multiboot/multiboot.html), which I did not fetch for this chapter; the offsets used below are the ones the kernel works with under QEMU, which is how they were checked);
2. **initialises a minimal execution environment**: a stack, a descriptor table of its own, interrupt handlers;
3. **writes output through a device interface**: the serial port (`COM1`, I/O port `0x3F8`);
4. **demonstrates processor and memory concepts**: it reads the processor's identity (`CPUID`) and mode (`CR0`), the memory map from the boot loader, tests the RAM that map calls usable, survives an exception, and enables paging and survives a page fault;
5. ends by telling QEMU to exit through the `isa-debug-exit` device, so that a test can know that the kernel ran to its end.

Zig is the language. **Assembly is allowed only where Zig cannot express the instruction**, and each use is explained: the reference kernel has two small places (the first instructions and the interrupt entry stubs), plus one-line inline assembly for `in`, `out`, `cpuid`, control-register moves, `lgdt`, `lidt`, `invlpg`. No C. Zig's standard library is used only for formatting and integer helpers (nothing in it needs an operating system).

## 35.2 The specification: what the kernel prints

The acceptance test knows nothing about your code. It looks at the **serial output** and the **exit status**. Every line starts with `bm: `. These lines must appear, **in this order**; other `bm: ` lines may appear between them (so you can add your own); a line that does not start with `bm: ` is an error.

| # | line | what it must mean |
|---|---|---|
| 1 | `bm: boot ok` | the kernel started and the serial port works |
| 2 | `bm: multiboot magic=0xNNNNNNNN` | the value the boot loader left in `EAX`; must be `0x2badb002` |
| 3 | `bm: cpu vendor=XXXXXXXXXXXX` | the 12 characters of `CPUID` leaf 0 |
| 4 | `bm: cr0=0xNNNNNNNN paging=off` | `CR0` before you touch it: bit 0 (protected mode) set, bit 31 (paging) clear |
| 5 | `bm: mem usable=N KiB regions=N` | from the boot loader's memory map: the total of the type-1 (usable) entries, and the number of entries |
| 6 | `bm: gdt loaded cs=0x.... ds=0x....` | after loading **your** global descriptor table: the code and data selectors, non-zero and different |
| 7 | `bm: memtest 0xAAAAAAAA..0xBBBBBBBB ok` | a write-and-read-back test of at least 64 KiB, above 1 MiB, inside **usable** RAM |
| 8 | `bm: idt loaded` | the interrupt descriptor table is installed |
| 9 | `bm: exception 0 (divide error) eip=0x........` | a divide error was raised on purpose and handled |
| 10 | `bm: recovered` | execution continued after the exception |
| 11 | `bm: paging on cr3=0x........` | paging is enabled; `CR3` is the page-aligned address of the page directory |
| 12 | `bm: page fault addr=0x........ err=0x........ mapped` | a **not-present** page above 1 MiB was touched, the handler mapped it, and the access was retried |
| 13 | `bm: paging ok` | the access that faulted then worked |
| 14 | `bm: done` | the last line |

After line 14 the kernel writes `0` to I/O port `0xF4` (the `isa-debug-exit` device, which QEMU is started with). QEMU then exits with status `(0 << 1) | 1 = 1`. Any other status means the kernel did not get there.

Fixed machine (the acceptance test starts QEMU like this; `run.sh` does the same): TCG (so that the instructions executed do not depend on this machine's processor), the machine `pc`, CPU model `qemu64`, `-m 64` and again `-m 128`, no default devices, no display, **`-no-reboot`** (a triple fault stops QEMU instead of restarting the kernel forever), and the exit device. The reference kernel's transcript:

```text
   QEMU (-kernel bm.elf)                                          your kernel
  +---------------------+      loads the ELF file at 1 MiB     +-----------------------------+
  | the "boot loader"   | -----------------------------------> |  .multiboot  header         |
  |                     |                                      |  .text .rodata .data .bss   |
  | 32-bit protected    |      EAX = 0x2BADB002 (magic)        |                             |
  | mode, paging OFF,   | -----------------------------------> |  _start:                    |
  | interrupts OFF,     |      EBX = address of the            |    save EAX, EBX            |
  | flat segments       | -----------------------------------> |    set ESP, call kmain      |
  +---------------------+      boot-information structure      +--------------+--------------+
                                                                              |
        COM1 (port 0x3F8)  <------ serial lines "bm: ..." -------------------+
        isa-debug-exit (0xF4) <---- outb(0xF4, 0): QEMU exits, status 1 ------+
```

<!-- run[1]: ./run.sh zig-out/bin/bm.elf -->
```console
$ ./run.sh zig-out/bin/bm.elf
bm: boot ok
bm: multiboot magic=0x2badb002
bm: cpu vendor=AuthenticAMD
bm: cr0=0x00000011 paging=off
bm: mem usable=65023 KiB regions=7
bm: gdt loaded cs=0x0008 ds=0x0010
bm: memtest 0x00200000..0x002fffff ok
bm: idt loaded
bm: exception 0 (divide error) eip=0x00100804
bm: recovered
bm: paging on cr3=0x00108000
bm: page fault addr=0x00800000 err=0x00000002 mapped
bm: paging ok
bm: done
```

## 35.3 Milestones

Do these in order, running the acceptance test after each (it will say which line is missing: that is the next milestone).

| milestone | adds | the lines it brings | concepts and where they were taught |
|---|---|---|---|
| M1 | the header, the first instructions, the serial port | 1, 2 | Multiboot header and entry state ([Chapter 17](../17-building-a-bootloader/README.md)); the UART ([Chapter 19](../19-communicating-with-hardware/README.md)) |
| M2 | processor identity and mode | 3, 4 | `CPUID`, `CR0` |
| M3 | the memory map | 5 | the boot-information structure, e820-style entries |
| M4 | a descriptor table of your own; memory test | 6, 7 | segments, the far jump to reload `CS` |
| M5 | exceptions | 8, 9, 10 | the interrupt descriptor table, the entry stubs, faults vs traps ([Chapter 18](../18-interrupts-and-exceptions/README.md)) |
| M6 | paging and a page fault | 11, 12, 13 | two-level page tables, `CR2`, the page-fault error code |
| M7 | the exit, the documentation, the controls | 14 | the exit device; section 35.5 |

**The first rule of this project: make the transcript grow one line at a time, and never write line N+1 before line N passes.** A kernel that does not boot gives no message at all; the serial port is your only instrument (the other is gdb, exercise 2).

## 35.4 The test plan

The acceptance test is `accept.py KERNEL`. It does these checks, in this order, and says which fails:

1. **The transcript:** the 14 lines above, in order, nothing without the `bm: ` prefix.
2. **The exit:** QEMU exits by itself within 20 seconds, with status 1. (A kernel that loops or faults forever times out; one that triple-faults makes QEMU exit with status 0 under `-no-reboot`.)
3. **The values:** the magic is `0x2badb002`; `CR0` has bit 0 set and bit 31 clear; the usable memory is plausible for the machine (see below); at least three map entries; the selectors are non-zero and different; the memory test range is at least 64 KiB, at or above 1 MiB, inside the machine's RAM; the divide error was raised at an address inside the kernel; `CR3` is page-aligned; the page fault was on an address above 1 MiB with the error code's bit 0 (page present) **clear**.
4. **Two machines:** everything again with `-m 128` instead of `-m 64`. A kernel that hard-codes the size of the RAM passes the first and fails the second.
5. **Determinism:** a second run with the same machine prints exactly the same transcript.

"Plausible usable memory" needs an argument rather than a number. A PC has RAM from 0 to 640 KiB and from 1 MiB up; the 384 KiB in between belongs to the video memory and the BIOS and is never usable. The firmware also keeps its tables in a few KiB at the top of RAM. So, for `-m M`, usable memory is **more than `M × 1024 − 4096` KiB and at most `M × 1024 − 384` KiB**. The numbers come from that argument, not from the reference kernel's output.

### The controls

A test that has never failed has not been shown to test anything. The reference sources build **three more kernels, each with one deliberate fault** (`-Dfault=...` in `build.zig`, compiled into `bm-NAME.elf`), and the acceptance test must reject each of them:

| kernel | the fault | what the test must notice |
|---|---|---|
| `bm-no_idt.elf` | claims `idt loaded` and does not load it | the divide error finds no gate: a double fault, then a triple fault; QEMU shuts down; the transcript ends before line 9 |
| `bm-count_reserved.elf` | adds the *reserved* map entries to the usable total | an implausible amount of "usable" memory |
| `bm-no_pf_map.elf` | the page-fault handler returns without mapping the page | the access faults again, forever; no exit within 20 seconds |

<!-- run[1]: python3 accept.py zig-out/bin/bm-no_idt.elf --fast -->
```console
$ python3 accept.py zig-out/bin/bm-no_idt.elf --fast
FAIL (-m 64): missing or out of order: divide error (expected a line like 'bm: exception 0 \\(divide error\\) eip=0x([0-9a-f]+)')
FAIL (-m 64): QEMU exited with status 0; a kernel that finishes writes 0 to port 0xF4, which gives status 1
FAILED
```

<!-- run[1]: python3 accept.py zig-out/bin/bm-count_reserved.elf --fast -->
```console
$ python3 accept.py zig-out/bin/bm-count_reserved.elf --fast
FAIL (-m 64): usable memory 12648384 KiB is not plausible for -m 64 (expected between 61440 and 65152)
FAILED
```

The third one takes the full 20 seconds to be rejected, so it is not run here; `make test` runs it. The reference kernel:

<!-- run: python3 accept.py zig-out/bin/bm.elf -->
```console
$ python3 accept.py zig-out/bin/bm.elf
pass (-m 64): 14 lines in order, all values plausible
pass (-m 128): 14 lines in order, all values plausible
pass: the transcript is identical on a second run
ACCEPTED
```

## 35.5 The documentation requirement

A project is not finished when the tests pass. Your kernel's directory needs a `README` with:

1. **How to build and run it**, with the exact commands and the versions (Zig, QEMU).
2. **The boot interface**: what the loader promises at entry and where in your code you rely on each promise.
3. **The memory layout**: where the kernel, its stack, its tables sit (a diagram, like section 35.6).
4. **The design decisions** (one paragraph each): why Multiboot, why this stack size, why identity-map the first 4 MiB, what the handler does for each vector, what it does *not* do.
5. **What is not done**: every shortcut and limitation (the reference kernel has no `TSS`, no interrupt stack, no 64-bit mode, one stack for everything, no `ACPI`: see 35.9).
6. **How it was tested**, including what the tests cannot see.

## 35.6 Rubric

| criterion | points |
|---|---|
| The acceptance test passes (both machines, and the second run) | 30 |
| The three controls are rejected, and **you wrote at least one control of your own** and showed it rejected | 10 |
| Assembly is limited to what Zig cannot express, each use explained in a comment | 10 |
| The memory test and the memory-map walk are written so that the pure logic can be unit-tested on the host, and are | 10 |
| The exception handlers check what they assume (the faulting instruction, the address range) and stop with a message when it is wrong | 10 |
| The documentation of section 35.5 is complete and honest | 20 |
| A transcript of your own gdb session (breakpoint at `_start`, registers, the boot-information structure) | 10 |

## 35.7 The reference implementation

Eight source files, 533 lines in all. The kernel's memory, as the reference lays it out and as `nm` and `readelf` show it:

<!-- run: readelf -lW zig-out/bin/bm.elf | sed -n '/Program Headers/,/Section to Segment/p' -->
```console
$ readelf -lW zig-out/bin/bm.elf | sed -n '/Program Headers/,/Section to Segment/p'
Program Headers:
  Type           Offset   VirtAddr   PhysAddr   FileSiz MemSiz  Flg Align
  LOAD           0x001000 0x00100000 0x00100000 0x0000c 0x0000c R   0x1000
  LOAD           0x00100c 0x0010000c 0x0010000c 0x013a3 0x013a3 R E 0x1000
  LOAD           0x0023b0 0x001013b0 0x001013b0 0x00868 0x00868 R   0x1000
  LOAD           0x002c18 0x00101c18 0x00101c18 0x00018 0x083ec RW  0x1000
  GNU_EH_FRAME   0x002818 0x00101818 0x00101818 0x000bc 0x000bc R   0x4
  GNU_STACK      0x000000 0x00000000 0x00000000 0x00000 0x1000000 RW  0

 Section to Segment mapping:
```

```text
   0x00000000  +------------------------+
               | real-mode vectors, BDA |   the BIOS's; the boot information (0x9500 here)
   0x0009FC00  +------------------------+
               | EBDA, video, BIOS ROM  |   384 KiB that are never usable
   0x00100000  +------------------------+ <- 1 MiB: the kernel is loaded here
               | .multiboot  .text      |
               | .rodata .data          |
               | .bss: kernel_stack     |   16 KiB; the tables of 4 KiB each:
               |       page directory, table_low, table_demand, the IDT, the GDT
   0x00200000  +------------------------+ <- 2 MiB: the memory test writes here (1 MiB)
               | usable RAM             |
   0x00400000  +------------------------+ <- the identity-mapped part ends (4 MiB)
   0x00800000  +------------------------+ <- the demand-paged region: 4 MiB reserved in the directory,
               | not present until      |    every page "not present" until the page-fault handler maps it
               | the first fault        |
   0x00C00000  +------------------------+
               ...
   0x04000000  +------------------------+ <- 64 MiB: the top of RAM with -m 64
```

### The first instructions (`start.zig`)

At the first instruction there is no stack, and the loader's two values are in registers. A function cannot set its own stack up, so these few instructions are assembly: the one of the two places where it is needed.

<!-- listing: src/start.zig:1-28 -->
```zig
//! The first instructions.  QEMU's -kernel option loads a Multiboot ELF at 1 MiB and jumps to _start in 32-bit protected
//! mode, paging off, interrupts off, with the Multiboot magic in EAX and the address of the boot-information structure in EBX.
const MAGIC: u32 = 0x1BADB002;
const FLAGS: u32 = 0x00000002; // bit 1: please fill in the memory map

export const multiboot_header: [3]u32 align(4) linksection(".multiboot") = .{ MAGIC, FLAGS, 0 -% (MAGIC +% FLAGS) };

export var kernel_stack: [16384]u8 align(16) = undefined;
export var boot_magic: u32 = 0;
export var boot_info: u32 = 0;

// Assembly, and why: at the first instruction there is no stack, and a function cannot set up its own; the two values the
// boot loader left in registers must be saved before any compiled code can overwrite them.
comptime {
    asm (
        \\.section .text
        \\.global _start
        \\_start:
        \\    cli
        \\    mov %eax, boot_magic
        \\    mov %ebx, boot_info
        \\    lea kernel_stack + 16384, %esp
        \\    xor %ebp, %ebp
        \\    call kmain
        \\1:  hlt
        \\    jmp 1b
    );
}
```

The header is three 32-bit words: the magic `0x1BADB002`, flags, and a checksum chosen so that the three add up to zero. Flag bit 1 asks the loader for the memory map; without it QEMU would not fill it in.

### Reading the memory map (`logic.zig`)

The map is an array of variable-size entries; the first field of each says how long the rest is, so the next entry starts `size + 4` bytes on. The code is the pure part of the kernel (it takes bytes, returns numbers), so it is unit-tested on the host:

```text
   one entry of the memory map (packed, no padding); the next entry starts size + 4 bytes later

   offset   0         4                    12                   20        24
           +---------+--------------------+--------------------+---------+
           |  size   |  base address      |  length            |  type   |
           |  = 20   |  (64 bits)         |  (64 bits)         | 1=RAM,  |
           +---------+--------------------+--------------------+ 2=other +
             "the rest of this entry is 20 bytes", so the stride is 24 here
```

<!-- listing: src/logic.zig:17-42 -->
```zig
pub fn summarize(map: []const u8, count_reserved: bool) Summary {
    var off: usize = 0;
    var s = Summary{ .usable_kib = 0, .regions = 0 };
    while (off + 24 <= map.len) {
        const size = rd32(map, off);
        const e = MmapEntry{ .base = rd64(map, off + 4), .len = rd64(map, off + 12), .kind = rd32(map, off + 20) };
        if (e.kind == 1 or count_reserved) s.usable_kib += e.len / 1024;
        s.regions += 1;
        off += size + 4;
    }
    return s;
}

/// Is [start, start + len) inside one usable region?  (The memory test must not touch anything else.)
pub fn usable_range(map: []const u8, start: u64, len: u64) bool {
    var off: usize = 0;
    while (off + 24 <= map.len) {
        const size = rd32(map, off);
        const base = rd64(map, off + 4);
        const l = rd64(map, off + 12);
        const kind = rd32(map, off + 20);
        if (kind == 1 and start >= base and start + len <= base + l) return true;
        off += size + 4;
    }
    return false;
}
```

<!-- run: zig test src/logic.zig 2>&1 | tail -2 -->
```console
$ zig test src/logic.zig 2>&1 | tail -2
3/3 logic.test.linear address splitting...OK
All 3 tests passed.
```

### The descriptor table (`gdt.zig`)

The loader left a table of its own; the kernel installs one so that nothing depends on it. A descriptor is 64 bits; a flat segment covers all 4 GiB (base 0, limit `0xFFFFF` in 4 KiB units):

<!-- listing: src/gdt.zig:6-10 -->
```zig
/// base 0, limit 0xFFFFF in 4 KiB units (4 GiB), 32-bit (D=1), granularity 4 KiB (G=1), present, ring 0, the given type.
fn flat(access: u8) Desc {
    return 0xFFFF | (@as(u64, access) << 40) | (@as(u64, 0xC) << 52) | (@as(u64, 0xF) << 48);
}
var table: [3]Desc align(8) = .{ 0, flat(0x9A), flat(0x92) }; // 0x9A: present, code, readable; 0x92: present, data, writable
```

Loading the table does not change the segment registers: `CS` can only be reloaded by a **far jump** (or call or return), so `load()` ends with `ljmp $0x08, $1f` and then loads the data selectors by hand.

### Interrupts (`idt.zig`)

When a fault happens the processor looks up an 8-byte gate in the IDT, pushes `EFLAGS`, `CS`, `EIP` (and, for some vectors, an error code) on the current stack and jumps to the handler:

```text
   the stack when the handler starts          who pushed it
   (higher addresses at the top)

   +-----------------------------+
   | EFLAGS                      |   the processor
   | CS                          |   the processor
   | EIP                         |   the processor: the faulting instruction (a FAULT) or the next one (a trap)
   | error code                  |   the processor for vectors 8, 10-14, 17, 21, 29, 30; the stub pushes 0 for the rest
   | vector number               |   the stub
   | EAX ECX EDX EBX ESP EBP ESI |   pushal (EDI is pushed last, so it is the lowest)
   | EDI                         |
   | &Frame (the ESP just above) |   pushl %esp: the argument of the Zig function `dispatch`, which sees it as a struct
   +-----------------------------+
   (lower addresses at the bottom: the stack grows down)
```

This is the second place for assembly: the stubs must save every register and return with `iret`, and no compiled function can do either. One stub per vector pushes the vector number and jumps to one common routine; the stubs and their address table are written by a compile-time loop (gas syntax in a string):

<!-- listing: src/idt.zig:13-27 -->
```zig
pub const Frame = extern struct {
    edi: u32,
    esi: u32,
    ebp: u32,
    esp_saved: u32,
    ebx: u32,
    edx: u32,
    ecx: u32,
    eax: u32,
    vector: u32,
    error_code: u32,
    eip: u32,
    cs: u32,
    eflags: u32,
};
```

<!-- listing: src/idt.zig:95-125 -->
```zig
export fn dispatch(f: *Frame) callconv(.c) void {
    handled += 1;
    switch (f.vector) {
        0 => {
            hw.print("bm: exception 0 (divide error) eip=0x{x:0>8}\n", .{f.eip});
            // A divide error is a FAULT: the saved EIP is the faulting instruction itself, so returning would divide again.
            // The kernel's own code is `div %ecx`, encoded F7 F1 (two bytes): step over exactly that, and check it is that.
            const code: [*]const u8 = @ptrFromInt(f.eip);
            if (code[0] != 0xF7 or code[1] != 0xF1) {
                hw.puts("bm: the faulting instruction is not the expected div %ecx: stopping\n");
                hw.exit(3);
            }
            f.eip += 2;
        },
        14 => {
            const addr = hw.readCr2(); // the linear address that could not be translated
            if (!paging.in_demand_region(addr)) {
                hw.print("bm: unhandled page fault addr=0x{x:0>8} err=0x{x:0>8} eip=0x{x:0>8}\n", .{ addr, f.error_code, f.eip });
                hw.exit(2);
            }
            if (config.fault == .no_pf_map) return; // the control kernel: return without mapping; the access faults again, forever
            paging.map_page(addr);
            hw.print("bm: page fault addr=0x{x:0>8} err=0x{x:0>8} mapped\n", .{ addr, f.error_code });
        },
        else => {
            const n = if (f.vector < names.len) names[f.vector] else "reserved";
            hw.print("bm: unexpected exception {d} ({s}) error=0x{x:0>8} eip=0x{x:0>8}\n", .{ f.vector, n, f.error_code, f.eip });
            hw.exit(2);
        },
    }
}
```

Two things in `dispatch` are the lessons of the project. **A divide error is a fault**: the `EIP` the processor saved is the `div` itself, so returning would divide by zero again, forever; the handler must step over it, and it does so by checking that the two bytes at `EIP` are `F7 F1` (`div %ecx`) and adding 2, because a handler that adds 2 blindly to some other instruction would resume in the middle of one. And a page fault is **resumed**, not skipped: the handler repairs the cause (maps the page) and returns, and the processor retries the *same* instruction.

### Paging (`paging.zig`)

Two-level paging, 4 KiB pages: a linear address is 10 bits of directory index, 10 bits of table index, 12 bits of offset:

```text
   linear address 0x00800000
   31          22 21          12 11           0
  +--------------+--------------+--------------+
  |  0000000010  |  0000000000  | 000000000000 |      directory index 2, table index 0, offset 0
  +------+-------+------+-------+--------------+
         |              |
         v              v
   CR3 -> page directory  ->  directory entry 2  -> page table (table_demand)  -> entry 0
          (1024 entries)       "present, writable,       (1024 entries)            "not present":
                               table at 0x....."                                   the access faults;
                                                                                    the handler writes
                                                                                    0x00800000 | 3 here
```

<!-- listing: src/paging.zig:18-37 -->
```zig
pub fn enable() u32 {
    for (&table_low, 0..) |*e, i| e.* = @as(u32, @intCast(i)) * 4096 | P | RW;
    directory[logic.dir_index(0)] = @intFromPtr(&table_low) | P | RW;
    directory[logic.dir_index(DEMAND_BASE)] = @intFromPtr(&table_demand) | P | RW;
    const cr3: u32 = @intFromPtr(&directory);
    hw.writeCr3(cr3);
    hw.writeCr0(hw.readCr0() | 0x8000_0000); // CR0.PG
    return cr3;
}

pub fn in_demand_region(addr: u32) bool {
    return addr >= DEMAND_BASE and addr < DEMAND_BASE + DEMAND_SIZE;
}

/// Map the page that contains `addr` onto the physical page with the same number.
pub fn map_page(addr: u32) void {
    const page = addr & ~@as(u32, 0xFFF);
    table_demand[logic.table_index(addr)] = page | P | RW;
    hw.invlpg(page);
}
```

### The sequence (`main.zig`)

`kmain` is the transcript, in order. Its two pieces of low-level code are the memory test, which writes a pattern derived from the address and its complement, with `volatile` access so that the compiler cannot drop the loops, and the deliberate divide:

<!-- listing: src/main.zig:83-105 -->
```zig
fn memtest(base: u32, len: u32) bool {
    const words: [*]volatile u32 = @ptrFromInt(base);
    const n = len / 4;
    var i: u32 = 0;
    while (i < n) : (i += 1) words[i] = i *% 0x9E3779B1;
    i = 0;
    while (i < n) : (i += 1) if (words[i] != i *% 0x9E3779B1) return false;
    i = 0;
    while (i < n) : (i += 1) words[i] = ~(i *% 0x9E3779B1);
    i = 0;
    while (i < n) : (i += 1) if (words[i] != ~(i *% 0x9E3779B1)) return false;
    return true;
}

/// `div %ecx` with ECX = 0: the processor raises exception 0.  The handler steps over these exact two bytes (F7 F1).
fn divide_by_zero() void {
    asm volatile (
        \\xorl %%ecx, %%ecx
        \\movl $1, %%eax
        \\xorl %%edx, %%edx
        \\divl %%ecx
        ::: .{ .eax = true, .ecx = true, .edx = true });
}
```

## 35.8 Guided exercises

Solutions are in [`../../exercises/solutions/ch35/`](../../exercises/solutions/ch35/) (spoilers); `check_ch35.py` re-runs them all. The patches are applied to a copy of this chapter's sources and built there.

1. **QEMU's own account of the exceptions.** Run the kernel with `-d int -D LOG` and list the exceptions QEMU logged. Compare the address of the divide error with the `eip` the kernel printed, and decode the page fault's error code, bit by bit.
2. **The first instruction under gdb.** Start QEMU frozen with its gdb stub (`-S -gdb tcp:127.0.0.1:18651`; use `qemu-system-i386`, the same machine with the 32-bit register layout, which a 32-bit ELF needs), stop at `_start`, and read `EAX` and `EBX`. What is at `EBX`? Which bit of its first word says the memory map is valid?
3. **A memory test in memory you may not use.** Move the test to `0x90000` (patch `ex3.patch` is a one-line change). What does the kernel do, and what does the acceptance test say? Why does the kernel refuse instead of testing it?
4. **A second exception.** Add `ud2` (the instruction that is guaranteed to be undefined) and handle vector 6 the way vector 0 is handled. Why does the acceptance test still pass? Which vectors have an error code?
5. **Splitting addresses by hand.** For `0x00800000`, `0x00BFF123` and `0x00401000`: the directory index, the table index and the offset. Which of them can the kernel touch without a fault, which fault and are repaired, and which fault for good?

## 35.9 Independent challenge: interrupts from a device

Exceptions come from the processor; **interrupts** come from devices. Add a **timer**: re-program the two interrupt controllers (the 8259 pair) so that IRQ 0 arrives as vector 32, give the timer chip (the 8254, channel 0) a divisor for 100 interrupts a second, enable interrupts with `sti`, sleep in `hlt` until five ticks have been counted, and print `bm: timer 5 ticks` before the last line. The acceptance test must still accept the kernel. Things the exceptions did not need: the end-of-interrupt command, masks, and the knowledge that after reset the controller's vectors collide with the processor's exceptions (IRQ 0 would arrive as vector 8, the double fault).

## 35.10 Documentation exercise: the page-fault error code

Find the layout of the page-fault error code in the Intel Software Developer's Manual (Volume 3A, section 5.7, Figure 5-12; [the cached copy](../../../reference/manuals/vendor/intel-sdm.pdf)). State what bit 0 and bit 1 mean. Verify it by experiment: make the kernel **read** the unmapped page before it writes it, and compare the error code the handler prints with the one for a write.

## 35.11 What is and is not covered

- **Not done by the reference kernel:** a task-state segment, a separate stack for the double fault (so a stack overflow in a handler is a triple fault), the local APIC, `ACPI`, a second processor, 64-bit mode (the Multiboot interface starts 32-bit code; the kernels of [Chapters 17 and 18](../18-interrupts-and-exceptions/README.md) go to long mode), UEFI.
- **Machine-dependent:** the numbers in the transcript are those of QEMU with the TCG emulator and the model `qemu64`. With KVM the same kernel sees one more map entry (seen in [Chapter 16–17](../17-building-a-bootloader/README.md): 8 instead of 7), so the line `regions=` would differ; the acceptance test does not pin it for that reason. The vendor string (`AuthenticAMD`) is that of the model, not of this machine.
- **Tested here:** only QEMU 10.2.1 (`qemu-system-x86_64` for the tests, `qemu-system-i386` for the gdb exercise). The reference kernel has not been run on real hardware.

## Summary

- A bare-metal program is a handful of promises: the loader's (the magic, the information structure, flat segments, interrupts off) and yours (a stack, your tables). Write down each one you rely on.
- Specify the program by what it **prints**, then test with a program that does not share your code. The acceptance test is also a design tool: its failure message names the next milestone.
- **A test that has never failed has not been shown to work**: three kernels with one fault each, rejected for three different reasons.
- Faults and traps differ in what the saved `EIP` points at. A divide error is skipped (carefully); a page fault is **repaired and retried**.
- The only assembly needed was the first instructions and the interrupt stubs. Everything else is Zig, with one-instruction inline assembly where the language has no word for it.

## What to carry forward

[Chapter 36](../36-project-reusable-systems-component/README.md) is the last project: a library meant to be used by other people's programs, where the interface matters more than the machine. The method is the same: a specification, an acceptance test that any implementation can face, controls that must fail, and an honest list of what was not done.
