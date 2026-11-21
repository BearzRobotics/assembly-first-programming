# Chapter 17 — Building a Bootloader

<!-- diagrams: 5 -->

**Prerequisites:** [Chapter 16](../16-understanding-the-boot-process/README.md) (what the firmware does before your code runs, and what a boot disk looks like), Book 1 [Chapter 27](../../../book_001/chapters/27-bios/README.md) (a BIOS boot sector in real mode) and [Chapter 28](../../../book_001/chapters/28-uefi/README.md) (a UEFI application), Book 2 [Chapter 15](../../../book_002/chapters/15-elf-internals/README.md) (the ELF format, because the loader reads one). Chapters 3 and 4 of this book (Zig for systems programming, the workshop) set up the Zig 0.17.1 tools used here.

**By the end of this chapter you can:**
- Say what a bootloader is responsible for, and which of those jobs can be written in Zig and which only in assembly.
- Build a BIOS bootloader in three parts: a 512-byte boot sector, a real-mode-to-long-mode entry stub, and a loader written in Zig.
- Read the BIOS memory map (`INT 15h`, `E820h`), load an ELF kernel from a raw disk image, and pass it a boot-information structure.
- Run the whole thing headless under QEMU, test it, and debug it with gdb.
- Build the UEFI version of the same idea as a Zig application, and say what UEFI does for you that the BIOS path makes you do by hand.

Everything in this chapter runs under QEMU. Nothing is written to a real disk. The commands are checked by `make test` against Zig 0.17.1 and QEMU 10.2.1 with SeaBIOS 1.17.0 (the default BIOS of that QEMU) and the OVMF firmware of the Ubuntu `ovmf` package.

## 17.1 What a bootloader is for

When the firmware finishes, it hands your code a machine in a poorly defined state and 512 bytes of room (Chapter 16). A kernel wants something very different: the processor in 64-bit mode with paging on, a stack, the kernel's own file copied to where it was linked to run, a list of which memory is real, and a pointer to all of that. A **bootloader** is the program that bridges the two. Its jobs, in the order this one does them:

1. **Get more code into memory.** The firmware loads one sector; everything else must be read from the disk by that sector.
2. **Collect facts only the firmware can give**, while the firmware is still there to ask: the memory map, the boot drive.
3. **Establish the execution environment** the kernel expects: processor mode, page tables, a stack.
4. **Load the kernel image**: parse its file format, copy each segment to its address, clear the memory that must start zeroed.
5. **Pass boot information** in a defined structure.
6. **Jump** to the kernel's entry point and never come back.

```text
 power on        BIOS                  our three programs                                kernel
 ------->  [ firmware code ]  ->  [stage 1] -> [entry] -> [Zig loader] ------------->  [kmain]
                                    512 bytes   real->long   long mode                    long mode
                                    asm         asm          Zig                          Zig
                                    reads disk  E820, GDT,   parses ELF, copies          reads BootInfo
                                                page tables  segments, builds BootInfo
```

The assembly is small and fixed. The book's language policy (Zig first; C and assembly only where they serve a genuine purpose) is applied like this: **assembly where no Zig syntax exists for what is needed, and nowhere else.** A boot sector runs in 16-bit mode, which Zig cannot emit; switching processor modes needs `lgdt`, `mov cr0`, `wrmsr` and far jumps in a particular order. Reading a file format, copying segments, printing text, filling a structure: all Zig.

## 17.2 The plan: where everything goes

A bootloader is mostly a memory plan. Every address below is a choice written into the programs and checked by the tests.

```text
 physical memory (the low 1 MiB is the part real mode can address)

 0x00000 +------------------------------+
         | BIOS data, vector table      |
 0x01000 +------------------------------+
         | page tables (3 x 4 KiB)      |   PML4 0x1000, PDPT 0x2000, PD 0x3000
 0x04000 +------------------------------+
 0x06000 | BIOS memory map (E820)       |   u32 count, entries at +0x10, 24 bytes each
 0x07000 | kernel command line          |   one sector read from the disk
 0x07C00 | stage 1 (the boot sector)    |
 0x07E00 | entry code (asm)             |   294 bytes
 0x08E00 | Zig loader                   |   about 9 KiB
 0x10000 | loader stack (grows down)    |   top at 0x1F000
 0x20000 | the kernel FILE (ELF)        |   read here by stage 1: up to 96 KiB
 0x38000 +------------------------------+
         |        ...                   |
 0x100000+------------------------------+   1 MiB
         | the kernel, copied here by   |   .text, .rodata at 0x100000, 0x103000
         | the loader                   |
         +------------------------------+
```

The disk image has the same shape, because stage 1 reads it in four pieces:

```text
 sector (LBA)   contents                                       size       loaded to
 +-----------+------------------------------------------------+---------+-----------+
 | 0         | stage 1: the boot sector                       | 512 B   | 0x07C00   |
 | 1 - 64    | entry + loader, padded to 64 sectors           | 32 KiB  | 0x07E00   |
 | 65 - 256  | the kernel ELF file, padded to 192 sectors     | 96 KiB  | 0x20000   |
 | 257       | the command line, NUL terminated               | 512 B   | 0x07000   |
 +-----------+------------------------------------------------+---------+-----------+
```

**Why the kernel file goes through a bounce buffer.** The BIOS can only copy to addresses below 1 MiB, and the kernel is linked to run at 1 MiB (it must not collide with the BIOS and with this very loader). So the file is read to 0x20000 while the BIOS is still available, and the loader, which runs in long mode and can reach any address, copies the segments up to 0x100000.

<!-- run: ls -l out/stage1.bin out/entry.bin zig-out/bin/loader.bin zig-out/bin/kernel.disk out/disk.img | awk '{print $5, $NF}' -->
```console
$ ls -l out/stage1.bin out/entry.bin zig-out/bin/loader.bin zig-out/bin/kernel.disk out/disk.img | awk '{print $5, $NF}'
132096 out/disk.img
294 out/entry.bin
512 out/stage1.bin
17488 zig-out/bin/kernel.disk
9504 zig-out/bin/loader.bin
```

The sizes come from one build (`make`, which runs `zig build` and two assemblies). The kernel file on the disk (`kernel.disk`) is a stripped copy of the kernel; the one with debug information, `zig-out/bin/kernel`, is only for gdb (§17.8).

> **Look it up.** The BIOS services used here are documented in Ralf Brown's interrupt list; the repository keeps the pages for [INT 13h](../../../reference/manuals/vendor/ctyme-int-13.html) (disk) and [INT 10h](../../../reference/manuals/vendor/ctyme-int-10.html) (video). The extended read (function 42h) and the E820 memory-map call are described there and in the ACPI specification's "System Address Map Interfaces". We did not find the ACPI specification among the cached manuals, so the layout of an E820 entry below is checked by running, not by quoting.

## 17.3 Stage 1: the boot sector

Stage 1 is Chapter 27's boot sector with one new job: it reads more of the disk. The BIOS gives one sector and the boot drive number in `dl`; this program uses `INT 13h` function 42h ("extended read"), which takes a small structure, the **disk address packet**, naming a starting sector (LBA, a plain sector number: no cylinders and heads), a count, and a segment:offset address to read to.

<!-- listing: boot/stage1.s:8-32 -->
```gas
_start:
    cli
    xor   ax, ax
    mov   ds, ax
    mov   es, ax
    mov   ss, ax
    mov   sp, 0x7C00                # stack grows down from the sector
    sti
    cld
    mov   [drive], dl               # the BIOS passes the boot drive in dl

    # three reads (a DAP = "disk address packet" says what to read and where to put it)
    mov   si, offset dap_loader     # LBA 1..64   -> 0000:7E00   (entry code + Zig loader)
    call  read
    mov   si, offset dap_kernel1    # LBA 65..128 -> 2000:0000
    call  read
    mov   si, offset dap_kernel2    # LBA 129..192 -> 2800:0000
    call  read
    mov   si, offset dap_kernel3    # LBA 193..256 -> 3000:0000
    call  read
    mov   si, offset dap_cmdline    # LBA 257      -> 0000:7000   (the command line, NUL terminated)
    call  read
    mov   dl, [drive]
    mov   ax, 0x7E00
    jmp   ax                        # run what we loaded
```

Three things to notice:

- **`dl` is saved first.** The BIOS tells you which drive it booted from exactly once, in a register that the next BIOS call may overwrite. A loader that hard-codes drive `0x80` works in QEMU and fails on a USB stick.
- **Reads are in chunks of 64 sectors.** Function 42h accepts up to 127 sectors, but some BIOSes are pickier, and 64 sectors is 32 KiB, an exact power of two. The kernel needs three reads (96 KiB).
- **Carry means error.** `jc` after the call is the whole error handling. The real-mode program has no way to print through the serial port without more code, so on failure it writes `disk read error` through the BIOS video service and halts.

The packets and the signature are data at the end of the sector:

<!-- listing: boot/stage1.s:56-67 -->
```gas
drive: .byte 0
msg:   .asciz "disk read error"

.balign 4
dap_loader:  .byte 0x10, 0; .word 64; .word 0x7E00, 0x0000; .quad 1
dap_kernel1: .byte 0x10, 0; .word 64; .word 0x0000, 0x2000; .quad 65
dap_kernel2: .byte 0x10, 0; .word 64; .word 0x0000, 0x2800; .quad 129
dap_kernel3: .byte 0x10, 0; .word 64; .word 0x0000, 0x3000; .quad 193
dap_cmdline: .byte 0x10, 0; .word 1;  .word 0x7000, 0x0000; .quad 257

.org 510
.word 0xAA55
```

Each `.word` pair is `offset, segment`. `2000:0000` and `0x20000` are the same address: real mode forms an address as segment × 16 + offset (Book 1, Chapter 27).

The build is the same two commands as in Book 1:

<!-- run: make -s -B out/stage1.bin 2>&1 && xxd -s 480 out/stage1.bin | tail -2 -->
```console
$ make -s -B out/stage1.bin 2>&1 && xxd -s 480 out/stage1.bin | tail -2
000001e0: 0000 0000 0000 0000 0000 0000 0000 0000  ................
000001f0: 0000 0000 0000 0000 0000 0000 0000 55aa  ..............U.
```

`llvm-mc` assembles for the `x86_64-unknown-none` triple (`.code16` in the source switches the encoding to 16-bit); `ld -Ttext=0x7C00 --oformat=binary` places it where the BIOS will load it and writes the bytes only. The last two bytes are the signature `55 AA`.

## 17.4 Entry: from real mode to long mode

Stage 1 jumps to 0x7E00, the first byte of **`entry.s`**. It runs in 16-bit real mode and must end in 64-bit long mode. In order:

1. **Ask the BIOS for the memory map**, because after the mode switch there is no BIOS to ask.
2. **Enable the A20 line** (a leftover of the 8086 that makes the 21st address bit work).
3. **Protected mode**: load a GDT, set `CR0.PE`, far-jump to reload `CS`.
4. **Page tables**: an identity map (virtual address = physical address) of the first 1 GiB, with 2 MiB pages.
5. **Long mode**: PAE on, `CR3`, `EFER.LME`, paging on, far-jump into a 64-bit code segment.
6. **Call the Zig loader.**

```text
                  real mode        protected mode        long mode (compatibility)    long mode (64-bit)
 entry.s:        16-bit code  --->  32-bit code  ------>  paging turns on  ------->   64-bit code
                  int 15h E820      lgdt                  CR4.PAE, CR3, EFER.LME     lm64: call the loader
                  A20               mov cr0, PE           mov cr0, PG                (Zig, rsp = 0x1F000)
                                    ljmp 0x08:pm32                                   ljmp 0x18:lm64
```

The memory-map loop is the one place where the BIOS interface is odd enough to need a closer look:

<!-- listing: boot/entry.s:20-43 -->
```gas
    # --- BIOS memory map: INT 15h, EAX=E820h, repeated until EBX comes back 0. Entries are 24 bytes at TABLE+16.
    xor   ax, ax
    mov   es, ax
    mov   di, TABLE + 16
    xor   ebx, ebx
    xor   ebp, ebp
.Le820:
    mov   eax, 0xE820
    mov   edx, 0x534D4150           # 'SMAP'
    mov   ecx, 24
    mov   dword ptr es:[di + 20], 1
    int   0x15
    jc    .Le820done
    cmp   eax, 0x534D4150
    jne   .Le820done
    test  ecx, ecx
    jz    .Lnext
    inc   ebp
    add   di, 24
.Lnext:
    test  ebx, ebx
    jnz   .Le820
.Le820done:
    mov   dword ptr es:[TABLE], ebp  # number of entries
```

`INT 15h` with `EAX = 0xE820` returns **one range per call** in a buffer at `es:di`, and a "continuation" value in `ebx` that is zero after the last range. The 24-byte entries are `base` (8 bytes), `length` (8), `type` (4), and extended attributes (4). The loop stores them from 0x6010 and the count at 0x6000. That table is exactly the `MemEntry` structure of `src/bootinfo.zig`, so Zig reads it in place with no conversion.

The path into long mode follows a documented sequence. The Intel SDM lists five steps for entering IA-32e mode: disable paging, set `CR4.PAE`, load `CR3`, set `IA32_EFER.LME`, enable paging (Vol. 3, section 12.8.5; page 3531 of [the PDF cached in the repository](../../../reference/manuals/vendor/intel-sdm.pdf); the section number differs between editions of the manual). Paging is already off when `entry.s` starts, so step 1 is a no-op, and the code does the other four in the SDM's order:

<!-- listing: boot/entry.s:78-91 -->
```gas
    # --- long mode: PAE on, CR3, EFER.LME, paging on
    mov   eax, cr4
    or    eax, 0x20
    mov   cr4, eax
    mov   eax, PML4
    mov   cr3, eax
    mov   ecx, 0xC0000080
    rdmsr
    or    eax, 0x100
    wrmsr
    mov   eax, cr0
    or    eax, 0x80000000
    mov   cr0, eax
    ljmp  0x18, offset lm64
```

> **Documentation exercise 1 (§17.12)** asks you to verify that order against the manual yourself.

The page tables map only the first 1 GiB, with 2 MiB pages: 512 entries of one table, 4 KiB. That is why `entry.s` needs only three 4 KiB tables (`PML4`, `PDPT`, `PD`) and why the kernel must live below 1 GiB (the loader enforces it in Exercise 4).

```text
 CR3 -> PML4 (0x1000)         PDPT (0x2000)          PD (0x3000)
        [0] ----------------> [0] ---------------->  [0]   -> 0x000000   (2 MiB page)
        [1..511] unused       [1..511] unused         [1]   -> 0x200000
                                                      ...
                                                      [511] -> 0x3FE00000
 flags 0x83 = present | writable | "this entry maps a 2 MiB page"
```

**Why this part is assembly.** Each instruction here changes what the *next* instruction means: after `mov cr0, eax` sets `PE`, the very next instruction is decoded as 32-bit code. No compiler can order that; the code is also only 294 bytes. Everything that follows is Zig.

## 17.5 The Zig loader

The loader is an ordinary Zig program that happens to run with no operating system. What makes it "freestanding" is in `build.zig`:

<!-- listing: build.zig:5-14 -->
```zig

    // Freestanding x86-64: no operating system under the program. No red zone (an interrupt would trample it), no SSE
    // (nobody has enabled the SIMD state yet), and no libc.
    const target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .freestanding,
        .abi = .none,
        .cpu_features_sub = std.Target.x86.featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 }),
        .cpu_features_add = std.Target.x86.featureSet(&.{.soft_float}),
    });
```

- **`.os_tag = .freestanding`**: no operating system, so no `std.fs`, no `std.process`, no allocator provided; the program defines its own entry point (`_start`).
- **No red zone**: the System V ABI lets a function use 128 bytes below its stack pointer without adjusting it. An interrupt (Chapter 18) would overwrite them. Kernels disable it; `.red_zone = false` in the module options.
- **No SSE and no AVX**: the compiler may use SSE registers for ordinary copies, but SIMD state is not enabled (it is `CR0`, `CR4` and `XSAVE` work), and the first such instruction would fault. `soft_float` makes floating-point operations compile to software.
- **`.ReleaseSafe`**: the checks for out-of-bounds indexing and integer overflow stay on. A freestanding program needs a panic handler (`pub const panic = std.debug.FullPanic(fail)` in the sources) and its output goes to the serial port. In Zig 0.17.1 the `Debug` mode of this configuration did not compile for me: the undefined-behavior runtime wanted SSE and the compiler stopped with "failed to select fpext f128 f64" and "emit MIR failed" (a compiler limitation I report, not something the book can fix).

The loader is placed at 0x8E00 by a linker script (`loader/link.ld`), which also makes `_start` the first bytes of the file, because `entry.s` jumps to that address. `zig build` turns the ELF into a flat binary (`addObjCopy(.{ .format = .binary })`).

The loader's work is the function that parses the kernel's ELF file:

<!-- listing: loader/main.zig:63-87 -->
```zig
/// Copy every PT_LOAD segment of the ELF file at `kernel_file` to its physical address; return the entry point.
fn loadKernel(out: *bootinfo.BootInfo) usize {
    const base: [*]const u8 = @ptrFromInt(kernel_file);
    const eh: *const elf.Elf64.Ehdr = @ptrCast(@alignCast(base));
    if (!std.mem.eql(u8, &eh.ident.magic, elf.MAGIC)) die("the kernel file is not an ELF file", .{});
    if (eh.ident.class != .@"64") die("the kernel is not a 64-bit ELF file", .{});
    if (eh.machine != .X86_64) die("the kernel is not for x86-64", .{});

    var lo: u64 = std.math.maxInt(u64);
    var hi: u64 = 0;
    const ph: [*]const elf.Elf64.Phdr = @ptrCast(@alignCast(base + eh.phoff));
    for (ph[0..eh.phnum]) |p| {
        if (p.type != .LOAD) continue;
        if (p.offset + p.filesz > kernel_file_max) die("segment outside the {d} bytes that were read", .{kernel_file_max});
        const dst: [*]u8 = @ptrFromInt(p.paddr);
        @memcpy(dst[0..p.filesz], base[p.offset..][0..p.filesz]);
        @memset(dst[p.filesz..p.memsz], 0); // .bss: the file has no bytes for it
        serial.print("loader:   segment {x} +{d} (file {d} bytes)\n", .{ p.paddr, p.memsz, p.filesz });
        lo = @min(lo, p.paddr);
        hi = @max(hi, p.paddr + p.memsz);
    }
    out.kernel_phys_start = lo;
    out.kernel_phys_end = hi;
    return eh.entry;
}
```

It reads the ELF header with the types of `std.elf` (`std.elf.Elf64.Ehdr` and `Phdr` in 0.17.1: an older spelling, `Elf64_Ehdr`, still exists but the `Phdr` struct is only in the nested form), checks three things about the file (magic, 64-bit class, x86-64 machine), then does what every ELF loader does: for each `PT_LOAD` segment, copy `filesz` bytes to `paddr` and zero the rest up to `memsz`. That is the **`.bss` rule**: the file holds no bytes for zero-initialized data, and the loader must create them (Book 2, Chapter 15 shows the same two numbers in `readelf -l`).

> **Look it up.** The ELF program header and its fields (`p_offset`, `p_paddr`, `p_filesz`, `p_memsz`): the [ELF specification](../../../reference/manuals/vendor/elf-tis-1.2.pdf), Book III ("Program Header" in the "Program Loading" part), and `man 5 elf`.

The loader prints to the serial port with the same 56-line module as the kernel (`src/serial.zig`): initialize the UART (baud divisor, 8 data bits), wait for the transmit-ready bit, write the byte. Port I/O needs the `in` and `out` instructions, which Zig has no syntax for: two inline-assembly lines, each a single instruction, are the only assembly in the loader.

## 17.6 The kernel and the boot-information contract

The kernel is also freestanding Zig, linked at 1 MiB (`kernel/link.ld`). Its entry point is `kmain(info: *const BootInfo)`. The loader calls it as a normal function, so by the System V rules the pointer arrives in `rdi`. The contract is one file that both programs import, so they cannot disagree about it:

<!-- listing: src/bootinfo.zig:6-45 -->
```zig

/// One BIOS memory-map entry, exactly as INT 15h/E820 wrote it (24 bytes).
pub const MemEntry = extern struct {
    base: u64,
    length: u64,
    kind: u32,
    attrs: u32,

    pub const usable: u32 = 1;
    pub const reserved: u32 = 2;
    pub const acpi_reclaimable: u32 = 3;
    pub const acpi_nvs: u32 = 4;
    pub const bad: u32 = 5;
};

pub const BootInfo = extern struct {
    magic: u64 = magic,
    version: u32 = 1,
    mmap_count: u32,
    mmap: u64, // address of the first MemEntry
    cmdline: u64, // address of a NUL-terminated string
    kernel_phys_start: u64, // lowest and highest physical address the kernel's segments occupy
    kernel_phys_end: u64,
    boot_drive: u32 = 0,
    _pad: u32 = 0,

    pub fn entries(self: *const BootInfo) []const MemEntry {
        const p: [*]const MemEntry = @ptrFromInt(self.mmap);
        return p[0..self.mmap_count];
    }

    pub fn commandLine(self: *const BootInfo) []const u8 {
        const p: [*:0]const u8 = @ptrFromInt(self.cmdline);
        return std.mem.span(p);
    }
};

comptime {
    std.debug.assert(@sizeOf(MemEntry) == 24);
    std.debug.assert(@sizeOf(BootInfo) == 56);
```

```text
 BootInfo, 56 bytes (its address is passed in rdi)       MemEntry, 24 bytes (one per E820 range)
 +------+-------------------+------+--------------------+  +------+----------+------+-----------------+
 | off  | field             | type | meaning            |  | off  | field    | type | meaning         |
 +------+-------------------+------+--------------------+  +------+----------+------+-----------------+
 | 0    | magic             | u64  | "AFFOBOOT"         |  | 0    | base     | u64  | first byte      |
 | 8    | version           | u32  |                    |  | 8    | length   | u64  | size in bytes   |
 | 12   | mmap_count        | u32  | how many MemEntry  |  | 16   | kind     | u32  | 1 usable ...    |
 | 16   | mmap              | u64  | address of first   |  | 20   | attrs    | u32  | ACPI 3.0 flags  |
 | 24   | cmdline           | u64  | NUL-terminated     |  +------+----------+------+-----------------+
 | 32   | kernel_phys_start | u64  |                    |
 | 40   | kernel_phys_end   | u64  |                    |
 | 48   | boot_drive        | u32  |                    |
 | 52   | _pad              | u32  |                    |
 +------+-------------------+------+--------------------+
```

`extern struct` gives C layout (fields in order, natural alignment). Two compile-time assertions at the bottom pin the sizes, so a change that moves a field fails the build before it can fail at boot. The `version` field is how a real kernel and loader evolve apart: a new loader fills in new fields and bumps the number.

Boot it:

<!-- run: python3 -I qemu_boot.py out/disk.img --decode -->
```console
$ python3 -I qemu_boot.py out/disk.img --decode
loader: running in long mode
loader: BIOS memory map has 7 entries, 65023 KiB usable
loader:   segment 100000 +9830 (file 9830 bytes)
loader:   segment 103000 +816 (file 816 bytes)
loader: kernel at 100000..103330, entry 100000
loader: jumping to the kernel
kernel: hello from the kernel
kernel: scenario hello
kernel: boot information version 1, command line "scenario=hello"
kernel: the BIOS memory map has 7 entries:
kernel:   00000000 +0009fc00 usable
kernel:   0009fc00 +00000400 reserved
kernel:   000f0000 +00010000 reserved
kernel:   00100000 +03ee0000 usable
kernel:   03fe0000 +00020000 reserved
kernel:   fffc0000 +00040000 reserved
kernel:   fd00000000 +300000000 reserved
kernel: 65023 KiB usable
[guest exit code 16]
```

Read the output as the story of the boot: the loader ran in long mode, found seven memory-map entries, copied two segments (code and read-only data; the numbers are `paddr`, `memsz`, and how many bytes came from the file), and jumped; the kernel checked the magic number, read the command line from the disk's last sector and printed the memory map. The last line is the **guest exit code** (§17.7). The memory map is the interesting part:

- the first two entries describe the conventional memory below 640 KiB (`0x9fc00` bytes usable, 639 KiB, then 1 KiB the BIOS keeps for its own data);
- `0xf0000` to `0xfffff` is the BIOS ROM;
- `0x100000` to `0x3fdffff` is the rest of the 64 MiB we gave QEMU, minus 128 KiB at the top for the ACPI tables;
- `0xfffc0000` is the firmware flash, and the last entry, at `0xfd00000000` (about 1 TiB, far above the RAM), is address space the platform reserves for itself.

<!-- expect: python3 -I qemu_boot.py out/disk.img --decode => 7 entries -->
`7 entries` and `65023 KiB usable` are for `-m 64`, with QEMU's software emulator (`-accel tcg`): with KVM acceleration QEMU reports one more entry, an 8-entry map, so all the tests in this book pin the accelerator.

## 17.7 Testing a machine that has no screen

Everything in the output above arrived through the serial port, because `-serial stdio` connects the guest's first serial port to the host's standard output. The test harness `qemu_boot.py` uses four options, each a QEMU feature you can use by hand:

| Option | What it does |
|---|---|
| `-display none` | no window: the machine is headless |
| `-serial stdio` | COM1 is our standard output |
| `-device isa-debug-exit,iobase=0xf4,iosize=0x04` | a port the guest writes to end the emulator; QEMU's own exit status becomes `(value << 1) \| 1` |
| `-drive ...,snapshot=on` | writes go to a temporary overlay: the image is never changed |

The exit-status trick is how a test learns *how* the guest ended: the kernel's last line `serial.qemuExit(0x10)` makes QEMU exit with status 33 (`0x10 << 1 | 1`), which the script turns back into 16. The loader and the kernel use other values for their failures (`0x7E` loader error, `0x7D` bad boot-information magic, `0x7F` panic), so a test can tell *which stage* failed.

<!-- run: python3 -I qemu_boot.py out/disk.img --cmdline "scenario=other words=1" --decode | grep -F 'command line' -->
```console
$ python3 -I qemu_boot.py out/disk.img --cmdline "scenario=other words=1" --decode | grep -F 'command line'
kernel: boot information version 1, command line "scenario=other words=1"
```

`--cmdline` writes a different string into the last sector of a temporary copy of the image. That is **passing boot information** in its simplest form: the loader does not interpret the command line, it only tells the kernel where it is, and `src/cmdline.zig` (a 22-line function with a unit test) finds `key=value` words. The test runs on the host, with no emulator:

<!-- run: zig test src/cmdline.zig 2>&1 | tail -1 -->
```console
$ zig test src/cmdline.zig 2>&1 | tail -1
All 1 tests passed.
```

The unit tests (`zig build test`) cover the pieces that are plain functions (`bootinfo.zig` layout and `cmdline.zig`); the boot itself is tested only by running it. That split, **test the logic on the host, test the integration in the emulator**, is the pattern for the rest of Part IV.

## 17.8 When the boot fails: finding the stage

A boot that fails says very little, so the first question is always *which stage was the last to run*. Two experiments show how.

**A kernel file that is not an ELF file.** Stage 1 does not look inside the kernel. Change the first byte of the kernel file, at byte 33,280 of the image (`7f 45 4c 46` is `\x7fELF`), and the loader should refuse:

<!-- run: python3 -I corrupt.py out/disk.img 33280 00 out/corrupt.img; python3 -I qemu_boot.py out/corrupt.img --decode -->
```console
$ python3 -I corrupt.py out/disk.img 33280 00 out/corrupt.img; python3 -I qemu_boot.py out/corrupt.img --decode
loader: running in long mode
loader: BIOS memory map has 7 entries, 65023 KiB usable
loader: the kernel file is not an ELF file
[guest exit code 126]
```

The message came from Zig code (`die(...)`), and the exit code `126` is `0x7E`, the loader's own failure code. A boot that stops without a message at all is earlier than that: stage 1 or the entry code, where there is no serial output, and the tool is the debugger.

**Stopping inside the loader with gdb.** QEMU can freeze the guest before its first instruction and expose a gdb server (`-S -gdb tcp::PORT`). `loader` (not `loader.bin`) is the ELF file with debug information, so gdb knows the function names even though the program runs at an address no operating system gave it:

<!-- run: python3 -I qemu_boot.py out/disk.img --gdb loader.gdb 19601 2>&1 | grep -v '^warning' -->
```console
$ python3 -I qemu_boot.py out/disk.img --gdb loader.gdb 19601 2>&1 | grep -v '^warning'
0x000000000000fff0 in ?? ()
Hardware assisted breakpoint 1 at 0x925b: file main.zig, line 73.

Breakpoint 1, main.loadKernel () at main.zig:73
73	    const ph: [*]const elf.Elf64.Phdr = @ptrCast(@alignCast(base + eh.phoff));
#0  main.loadKernel () at main.zig:73
#1  main.main () at main.zig:48
#2  0x0000000000008e2c in main._start () at main.zig:31
0x20000:	0x7f	0x45	0x4c	0x46
0x20018:	0x0000000000100000
0x20038:	3
[Inferior 1 (process 1) detached]
```

`hbreak` is a *hardware* breakpoint: gdb cannot patch instructions in a machine that is still switching modes. The breakpoint is on the first line after the three checks of the ELF header (`main.zig:73`: gdb moves a breakpoint to the next line that has code), so the output is the machine as it stands there: the three frames of the stack are `loadKernel`, the loader's `main` and its entry point `_start` (the `0x8e2c` is where `_start` called `main`: the loader's address plus a little), and the three `x` commands read the kernel's ELF header straight from memory at 0x20000, where stage 1 put the file: the magic `7f 45 4c 46`, `e_entry` (the 8 bytes at offset 24: `0x100000`) and `e_phnum` (the 2 bytes at offset 56: 3 program headers, two to load and a `GNU_STACK` entry that only says the stack need not be executable). Nothing has been copied yet. (I read the header as raw memory because gdb could not show the fields of the optimized `eh` variable by name.)

A third tool is QEMU's own log: `-d int,cpu_reset -D file` records every exception and every reset, which is how a **triple fault** (an exception while handling an exception, which resets the processor, and with `-no-reboot` ends QEMU) is recognized from the outside. Chapter 18 uses it.

## 17.9 The UEFI version

On a UEFI machine none of §17.4 is needed, and the assembly disappears entirely. The firmware already runs the processor in long mode with paging on, has a console, and offers the memory map as a *function call*. The program is an ordinary PE32+ file; in Zig it is another target:

<!-- listing: build.zig:35-43 -->
```zig
    // the UEFI application: a PE32+ file the firmware loads (UEFI is its own target: x86_64-uefi)
    const uefi_target = b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .uefi, .abi = .msvc });
    const uefi_exe = b.addExecutable(.{
        .name = "bootx64",
        .root_module = b.createModule(.{ .root_source_file = b.path("uefi/main.zig"), .target = uefi_target, .optimize = optimize }),
    });
    b.installArtifact(uefi_exe);

    // host-side unit test of the boot-information layout
```

and the program is a `main` function the firmware calls, with the **System Table** pointer stored in `std.os.uefi.system_table` before `main` runs:

<!-- listing: uefi/main.zig:7-35 -->
```zig
fn print(comptime fmt: []const u8, args: anytype) void {
    var narrow: [512]u8 = undefined;
    var wide: [1024]u16 = undefined;
    const text = std.fmt.bufPrint(&narrow, fmt, args) catch "(message too long)\r\n";
    // UEFI text output wants NUL-terminated UTF-16 and CR LF line ends
    const n = std.unicode.utf8ToUtf16Le(wide[0 .. wide.len - 1], text) catch 0;
    wide[n] = 0;
    _ = uefi.system_table.con_out.?.outputString(@ptrCast(&wide)) catch {};
}

pub fn main() uefi.Status {
    const bs = uefi.system_table.boot_services.?;
    print("uefi: hello from a Zig UEFI application\r\n", .{});
    print("uefi: firmware revision {x}\r\n", .{uefi.system_table.hdr.revision});

    const info = bs.getMemoryMapInfo() catch return .aborted;
    // the buffer itself is allocated from the map, which may add descriptors: leave room for a few more
    const size = (info.len + 8) * info.descriptor_size;
    const buffer = bs.allocatePool(.loader_data, size) catch return .out_of_resources;
    const map = bs.getMemoryMap(@alignCast(buffer)) catch return .aborted;

    var conventional_pages: u64 = 0;
    var it = map.iterator();
    while (it.next()) |d| {
        if (d.type == .conventional_memory) conventional_pages += d.number_of_pages;
    }
    print("uefi: memory map has {d} descriptors of {d} bytes, {d} KiB conventional\r\n", .{ map.info.len, map.info.descriptor_size, conventional_pages * 4 });
    print("uefi: shutting down\r\n", .{});
    uefi.system_table.runtime_services.resetSystem(.shutdown, .success, null);
```

`getMemoryMapInfo` asks how big the map is, the program allocates a buffer from the firmware's pool (leaving room for the descriptors that the allocation itself adds: a classic UEFI trap), and `getMemoryMap` fills it. A real UEFI loader would then do what the BIOS loader does (load the kernel, build a boot-information structure, jump) after calling `ExitBootServices`, which hands the machine over for good.

<!-- run: python3 -I uefi_boot.py zig-out/bin/bootx64.efi -->
```console
$ python3 -I uefi_boot.py zig-out/bin/bootx64.efi
uefi: hello from a Zig UEFI application
uefi: firmware revision 20046
uefi: memory map has 118 descriptors of 48 bytes, 212852 KiB conventional
uefi: shutting down
```

`uefi_boot.py` copies the program to `EFI/BOOT/BOOTX64.EFI` of a directory that QEMU presents as a FAT disk (`-drive file=fat:rw:DIR`: no mkfs, no mounting), and boots the OVMF firmware. The two lines before ours, `BdsDxe: loading ...` and `BdsDxe: starting ...`, are the firmware's boot manager choosing the disk; the script drops them (Chapter 16 shows them).

The revision number is the UEFI specification version in the System Table header (major number in the high 16 bits, minor and patch below: `0x20046` is version 2.7). The memory map has over a hundred descriptors, because UEFI describes every page's *use* (loader code, boot-services data, runtime data, conventional memory), not just whether it is free. The descriptor count can differ by one between two ways of starting the same firmware (I saw 118 and 119 with two different QEMU command lines), so this book does not pin it.

Compare the two paths:

| | BIOS (this chapter's `entry.s` + loader) | UEFI (`uefi/main.zig`) |
|---|---|---|
| Processor mode at your first instruction | 16-bit real mode | 64-bit long mode, paging on |
| Memory map | `INT 15h` call in real mode, before leaving it | `GetMemoryMap`, a function call |
| Console | none; you drive the UART yourself | `ConOut`, text, from the firmware |
| Your code's file format | raw bytes at a fixed address | PE32+ executable, found in a FAT partition |
| Services after boot | none you can rely on | Runtime Services (reset, time, variables) |
| Assembly needed | stage 1, mode switch | none |

## 17.10 What this loader does not do

Reporting limits is part of the job:

- It does **not check disk errors beyond the carry flag**, retry, or verify what it read (no checksum).
- It maps only the **first 1 GiB**, and the segment check of Exercise 4 is not in the loader you built (so a kernel linked at 0x8000 would overwrite the loader and fail confusingly).
- It does not read a file system. The kernel is at a fixed sector, so changing the kernel's size past 96 KiB means changing three numbers in stage 1 (and `mkdisk.py` refuses to build such an image).
- It does not pass a framebuffer, ACPI table pointers or a device tree. A real kernel needs the ACPI root table to find the other processors and devices.
- It runs on the BIOS's **emulated** disk interface: real hardware has BIOSes with quirks (a boot drive number other than `0x80`, an `INT 13h` that fails above 8 GiB without the extended read) that QEMU does not reproduce.
- It does not use **Secure Boot** or any signature check, on the BIOS path or the UEFI path.

## 17.11 Guided exercises

Solutions are in [`exercises/solutions/ch17`](../../exercises/solutions/ch17/); `check_ch17.py` re-runs every one.

**Exercise 1: the layout, from the image.** Using only `xxd` and `ls -l` on `out/disk.img`, show that the kernel's ELF magic is at byte offset 33,280 (LBA 65), that the command line is the last sector, and that the loader starts at byte `0x1000` of its 64-sector area. Why does `mkdisk.py` pad `entry.bin` to `0x1000`?

**Exercise 2: break the ELF file.** Corrupt the magic as in §17.8 and run it. Then try corrupting a different byte: the `e_machine` field. What does the loader say? Which exit code?

**Exercise 3: a `verbose` flag.** Change the kernel so the memory-map table is printed only when the command line has the word `verbose`. Build it with `zig build -Dkernel=PATH --prefix DIR` (the option exists for this) and boot it with and without the flag.

**Exercise 4: refuse unsafe segments.** Write `segmentOk(paddr, memsz) bool` that is true only if a segment lies wholly between 1 MiB and 1 GiB, with unit tests: the kernel's own two segments pass; a segment at 0x8000 (on top of the loader), at 0x20000 (on top of the kernel file), and one that ends beyond 1 GiB or wraps around the end of the address space fail.

**Exercise 5: read the boot information from the debugger.** Use `hbreak kmain` and gdb to print the `BootInfo` structure, the command line and the first memory-map entry. Which address does gdb show for `info`? Which memory region is it in?

## 17.12 Independent challenge, documentation exercise

**Challenge: `memsum`.** Write a kernel that prints a summary of the memory map by type (how many ranges, how many KiB) and the highest usable address. Check your numbers against the table the chapter's kernel prints **and** against an independent source: the SeaBIOS debug log (`-chardev file,id=d,path=LOG -device isa-debugcon,iobase=0x402,chardev=d`) states the RAM size.

**Documentation exercise 1.** Open the Intel SDM, Vol. 3, section on initializing IA-32e mode (page 3531 of the cached PDF). Write the five steps in their order. Then find them in `entry.s` and note which one is missing because the program starts with paging off.

**Documentation exercise 2.** In the UEFI specification (cached: `reference/manuals/vendor/uefi-2.11.pdf`), find `GetMemoryMap()` and say what the `MapKey` it returns is for. (Hint: it is the argument `ExitBootServices()` needs; what happens if the map changed between the two calls?)

## 17.13 Summary

- A bootloader gets code into memory, collects firmware facts, builds the execution environment, loads the kernel image, passes boot information and jumps. Everything on that list that can be written in a language with a type system should be.
- On BIOS, a boot sector and a mode-switch stub (294 bytes of assembly in two files) are unavoidable; the rest is Zig on a freestanding x86-64 target with no red zone and no SIMD.
- The memory map must be asked for *before* leaving real mode; the kernel file is read into low memory and copied up; boot information is one structure whose definition both programs import.
- On UEFI the same job is a Zig application with no assembly at all, because the firmware has already done the work of §17.4.
- A machine with no screen is tested through the serial port and the `isa-debug-exit` device, and debugged with QEMU's gdb server.

## 17.14 What to carry forward

- The disk layout, the `BootInfo` contract, `src/serial.zig` and `qemu_boot.py` are reused by [Chapter 18](../18-interrupts-and-exceptions/README.md), which builds a kernel that takes interrupts on top of this loader, and by Project 5 (a bootable bare-metal program).
- **Zig 0.17.1 facts recorded here:** `zig objcopy --strip-debug` on an ELF printed "unimplemented" (the stripped kernel is a second compile with `.strip = true`); `Debug` mode does not compile freestanding without SSE; `std.elf.Elf64.Phdr` is the 0.17.1 name; `std.os.uefi.system_table`, `tables.MemoryMapSlice` and `RuntimeServices.resetSystem` are what a UEFI `main` uses.
