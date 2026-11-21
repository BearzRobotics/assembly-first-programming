# Chapter 16 — Understanding the Boot Process

<!-- diagrams: 6 -->

**Prerequisites:** Book 1 [Chapter 27](../../../book_001/chapters/27-bios/README.md) (a BIOS boot sector, real mode) and [Chapter 28](../../../book_001/chapters/28-uefi/README.md) (a UEFI application), Book 2 [Chapter 15](../../../book_002/chapters/15-elf-internals/README.md) and [Chapter 16](../../../book_002/chapters/16-pe-coff-internals/README.md) (the ELF and PE formats that kernels and UEFI programs are stored in). Chapters 3 and 4 of this book (Zig for systems programming, the workshop) set up the Zig 0.17.1 tools used here.

**By the end of this chapter you can:**
- Describe what happens from the moment power arrives to the first instruction of a user-space program, and say which software is running at each step.
- Show, with a debugger attached to an emulator, the processor's very first instruction and the state the BIOS leaves a boot sector in.
- Read an MBR or GPT partition table, by hand and with a small Zig tool, and explain what a protective MBR is.
- Explain how a UEFI firmware finds and starts a program, and what a boot loader, a kernel and an initial RAM filesystem each contribute.
- Boot a real Linux kernel with a user-space program of your own (written in Zig) as its first process.
- Use QEMU as a boot-process microscope: freeze it, attach gdb, read the firmware's own log.

Everything here runs under QEMU 10.2.1 in software emulation, with SeaBIOS 1.17.0 and the OVMF firmware of Ubuntu's `ovmf` package. Nothing is written to a real disk.

## 16.1 From power-on to the first instruction

When power arrives the processor has no program, no memory contents it can trust, and no operating system. Its designers made one promise: **the first instruction is fetched from a fixed address**, and the platform makes sure that a ROM containing the firmware is there. On x86 that address is 16 bytes below 4 GiB. Everything that follows in this chapter is firmware and software building on that one promise.

```text
 power on
    |
    v
 +--------------+   +--------------------+   +--------------------+   +------------------+
 | processor    |   | firmware           |   | boot loader        |   | kernel           |
 | reset state  |-->| (BIOS or UEFI)     |-->| (one or more       |-->| (Linux, or the   |
 | first fetch  |   | initializes the    |   |  stages)           |   |  kernel of a     |
 | 0xFFFFFFF0   |   | hardware, finds a  |   | loads the kernel   |   |  later chapter)  |
 |              |   | boot device        |   | and its parameters |   | runs /init       |
 +--------------+   +--------------------+   +--------------------+   +------------------+
   hardware            ROM code                 disk or ESP file          then user space
```

Let us look at the very first instruction. QEMU can start a machine **frozen** (`-S`) and expose a gdb server (`-gdb tcp::PORT`); `qemu_lab.py gdb` starts it that way and runs a gdb script against it:

<!-- listing: reset.gdb:5-7 -->
```gdb
target remote 127.0.0.1:19501
info registers rip cs
x/5xb 0xfffffff0
```

<!-- run: python3 -I qemu_lab.py gdb out/hello.bin reset.gdb 19501 -->
```console
$ python3 -I qemu_lab.py gdb out/hello.bin reset.gdb 19501
0x000000000000fff0 in ?? ()
rip            0xfff0              0xfff0
cs             0xf000              61440
0xfffffff0:	0xea	0x5b	0xe0	0x00	0xf0
[Inferior 1 (process 1) detached]
```

Read it line by line. The machine has run **no instructions**: `rip` is `0xfff0` and `cs` is `0xf000`. In real-mode arithmetic `0xf000 * 16 + 0xfff0` would be `0xffff0` (the top 16 bytes of the first megabyte), but at reset the processor starts with the code segment's hidden **base** set to `0xffff0000`, so the first fetch is from `0xffff0000 + 0xfff0 = 0xfffffff0`. Intel's manual says exactly that (SDM Vol. 3, Table 12-1, page 3522 of [the PDF cached in the repository](../../../reference/manuals/vendor/intel-sdm.pdf): `EIP = 0000FFF0H`, `CS` selector `F000H`, base `FFFF0000H`). The five bytes at that address are `ea 5b e0 00 f0`, which is `jmp 0xf000:0xe05b`: a far jump into the BIOS proper at `0xfe05b`. The reset vector is only 16 bytes long, enough for one jump.

```text
 the top of the 32-bit address space after reset (the BIOS flash is mapped to the top)

 0xFFFFFFFF  +-------------------------------+
             | ... BIOS flash (256 KiB on    |
 0xFFFC0000  |     QEMU: a "reserved" range  |   <- the memory map of Chapter 17 lists it
             |     in the E820 table)        |
             +-------------------------------+
 0xFFFFFFF0  |  ea 5b e0 00 f0  jmp f000:e05b|   <- the first instruction
             +-------------------------------+
 ...
 0x000FE05B  |  the BIOS entry, copied below |   <- where the jump lands (the BIOS ROM also appears
             |  1 MiB: 0xF0000..0xFFFFF      |      at 0xF0000, so real-mode code can reach it)
```

> **Look it up.** Intel SDM Vol. 3, section "Processor Management and Initialization" (chapter 12 in the cached edition), Table 12-1 "IA-32 and Intel 64 Processor States Following Power-up, Reset, or INIT". AMD describes the same reset state in its Programmer's Manual Volume 2; the AMD manual is not among the cached documents.

## 16.2 BIOS boot

The **BIOS** (Basic Input/Output System) is firmware from the 1980s that PCs still emulate. Its contract with a boot program is small and fixed, and Book 1 Chapter 27 lives inside it:

1. Initialize the hardware and find the **boot devices** in the configured order.
2. Read the **first sector** (512 bytes) of the first device.
3. If the last two bytes of that sector are `55 AA` (the **boot signature**), copy the sector to physical address `0x7C00`, set `dl` to the number of the drive it came from, and jump to `0000:7C00` in 16-bit real mode.

That is the entire interface. The boot sector must be a program, because nothing else will run: not a file system, not a loader. The smallest one that proves it ran:

<!-- listing: boot/hello.s:10-29 -->
```gas
    cli
    xor   ax, ax
    mov   ds, ax
    mov   ss, ax
    mov   sp, 0x7C00
    mov   si, offset message
.Lnext:
    lodsb
    test  al, al
    jz    .Ldone
    mov   dx, 0x3F8
    out   dx, al
    jmp   .Lnext
.Ldone:
    mov   dx, 0xF4
    mov   al, 0x10                  # QEMU exits with status (0x10 << 1) | 1 = 33
    out   dx, al
.Lhang:
    hlt
    jmp   .Lhang
```

It writes a line to the first serial port (COM1, I/O port `0x3F8`: QEMU shows it on our terminal) and ends the emulator through the `isa-debug-exit` device (port `0xF4`): the same two ports are used in the next two chapters. Build and run it:

<!-- run: make -s -B out/hello.bin 2>&1; xxd -s 496 out/hello.bin; python3 -I qemu_lab.py boot out/hello.bin -->
```console
$ make -s -B out/hello.bin 2>&1; xxd -s 496 out/hello.bin; python3 -I qemu_lab.py boot out/hello.bin
000001f0: 0000 0000 0000 0000 0000 0000 0000 55aa  ..............U.
hello from the boot sector
[guest exit code 16]
```

The last two bytes are the signature `55 aa`; the output is the program's line, and the exit code 16 means the program ended the emulator itself. Now stop the machine *at the first instruction of the boot sector* and see what the BIOS left behind:

<!-- listing: bootsector.gdb:5-10 -->
```gdb
hbreak *0x7c00
continue
info registers rip cs
p/x $dl
x/8xb 0x7c00
x/2xb 0x7dfe
```

<!-- run: python3 -I qemu_lab.py gdb out/hello.bin bootsector.gdb 19502 -->
```console
$ python3 -I qemu_lab.py gdb out/hello.bin bootsector.gdb 19502
0x000000000000fff0 in ?? ()
Hardware assisted breakpoint 1 at 0x7c00

Breakpoint 1, 0x0000000000007c00 in ?? ()
rip            0x7c00              0x7c00
cs             0x0                 0
$1 = 0x80
0x7c00:	0xfa	0x31	0xc0	0x8e	0xd8	0x8e	0xd0	0xbc
0x7dfe:	0x55	0xaa
[Inferior 1 (process 1) detached]
```

The breakpoint is a hardware breakpoint (`hbreak`): gdb cannot write a breakpoint instruction into a machine that is still running 16-bit code in a mode gdb does not follow. At the stop: `cs` is 0 and `rip` is `0x7c00`; `dl` is `0x80`, the first hard disk (the BIOS tells a boot sector which drive it came from, exactly once, in a register); the eight bytes at `0x7c00` are the first eight bytes of the file (`fa 31 c0 8e d8 8e d0 bc` is `cli; xor ax,ax; mov ds,ax; mov ss,ax; mov sp,...`); and the two bytes at `0x7dfe` are the signature. The BIOS did nothing to the program: it copied 512 bytes and jumped.

The BIOS also keeps a log. SeaBIOS writes it to I/O port `0x402` when QEMU gives that port a character device (`-device isa-debugcon,iobase=0x402,chardev=...`): the firmware's own account of the boot, from the outside:

<!-- run: python3 -I qemu_lab.py bios out/hello.bin | grep -E 'qemu/e820|Booting from' -->
```console
$ python3 -I qemu_lab.py bios out/hello.bin | grep -E 'qemu/e820|Booting from'
qemu/e820: addr 0x000000fd00000000 len 0x0000000300000000 [reserved]
qemu/e820: addr 0x0000000000000000 len 0x0000000004000000 [RAM]
Booting from Hard Disk...
Booting from 0000:7c00
```

The two `e820` lines are the memory ranges the machine reports: 64 MiB of RAM and a reserved window high above it (Chapter 17 reads this list from inside the boot loader). The last two lines are the boot: `Booting from Hard Disk...`, then `Booting from 0000:7c00`: the segment and offset of the jump.

## 16.3 Boot devices and partition tables

A disk is a row of numbered 512-byte sectors (LBA 0, 1, 2, ...). Two layouts tell a PC what is on it.

**MBR (Master Boot Record), from 1983.** Sector 0 holds up to 440 bytes of boot code, a 4-byte disk signature, and four 16-byte partition entries, ending in `55 AA`. Each entry holds a flag (`0x80` = active), a type byte (`0x83` Linux, `0xEF` EFI system, `0xEE` protective, ...), the first sector (LBA) and the length in sectors, both 32-bit: so at most 2 TiB.

```text
 MBR: sector 0 (512 bytes)
 +-----------------------------------------------+----------+--------+--------+--------+--------+-------+
 | boot code (440 bytes)                         | disk id  | entry 1| entry 2| entry 3| entry 4| 55 AA |
 | (BIOS runs it at 0x7C00: the first stage)     | 4 bytes  | 16 B   | 16 B   | 16 B   | 16 B   |       |
 +-----------------------------------------------+----------+--------+--------+--------+--------+-------+
 0                                            440         444      446                                510
 entry: [flag 1][chs 3][type 1][chs 3][first lba 4][sectors 4]  (little-endian; type byte at +4, lba at +8)
```

**GPT (GUID Partition Table), part of the UEFI specification.** 64-bit sector numbers (so no 2 TiB limit) and GUIDs for partition types. A GPT disk still has an MBR at sector 0, the **protective MBR**: a single entry of type `0xEE` covering the whole disk, so that old tools see a disk that is "full" and do not treat it as empty and format it.

```text
 GPT disk                                                        (every number below is a sector, LBA)
 +--------+---------+-----------------+--------------------------------------+-----------------+--------+
 | LBA 0  | LBA 1   | LBA 2 ...       |  usable sectors: the partitions      | backup entries  | backup |
 |protect.| GPT     | partition       |  (first usable ... last usable)      | (copy of 2..33) | header |
 | MBR    | header  | entries         |                                      |                 | (last) |
 +--------+---------+-----------------+--------------------------------------+-----------------+--------+
 "EFI PART" at the start of LBA 1;  128 entries of 128 bytes each start at LBA 2 by default
```

`sfdisk` (part of util-linux) writes both formats into a plain file without root or a loop device, and a small Zig program reads them back. The parsing is a pure function over a byte slice, so it is unit-tested on the host with synthetic sectors:

<!-- listing: src/parts.zig:21-40 -->
```zig
pub fn parseMbr(s0: *const [sector]u8) Mbr {
    var m = Mbr{
        .signature_ok = s0[510] == 0x55 and s0[511] == 0xAA,
        .disk_id = std.mem.readInt(u32, s0[440..444], .little),
        .parts = .{ null, null, null, null },
    };
    for (&m.parts, 0..) |*slot, i| {
        const e = s0[446 + 16 * i ..][0..16];
        const kind = e[4];
        if (kind == 0) continue;
        slot.* = .{
            .index = @intCast(i + 1),
            .boot = e[0] == 0x80,
            .kind = kind,
            .first_lba = std.mem.readInt(u32, e[8..12], .little),
            .sectors = std.mem.readInt(u32, e[12..16], .little),
        };
    }
    return m;
}
```

Build the two images (the `Makefile` does it with fixed ids so they are repeatable) and look at them:

<!-- run: zig-out/bin/diskinfo out/mbr.img -->
```console
$ zig-out/bin/diskinfo out/mbr.img
boot signature (55 AA at 510): present
MBR disk id: 5ec0de01
MBR partition 1: type 83 active first 2048 sectors 8192
MBR partition 2: type ef first 10240 sectors 16384
```

<!-- run: zig-out/bin/diskinfo out/gpt.img -->
```console
$ zig-out/bin/diskinfo out/gpt.img
boot signature (55 AA at 510): present
MBR disk id: 00000000
MBR partition 1: type ee first 1 sectors 32767
GPT revision 10000, header 92 bytes, disk guid 11111111-2222-3333-4444-555555555555
GPT usable LBAs 2048..32734, backup header at 32767, 128 entries of 128 bytes at LBA 2
GPT partition 1: type c12a7328-f81f-11d2-ba4b-00a0c93ec93b first 2048 last 10239 name "ESP"
GPT partition 2: type 0fc63daf-8483-4772-8e79-3d69d8478480 first 10240 last 32239 name "root"
```

The MBR image has two partitions: Linux (`83`, active) at sector 2048, and an EFI system partition (`ef`) at 10240. The first usable sector is 2048, not 1: tools leave the first MiB free so partitions are aligned. The GPT image shows what the protective MBR looks like from the MBR side (`type ee`, first sector 1, 32,767 sectors: the whole disk except sector 0) and what the GPT says about itself: header revision `10000` (hexadecimal: 1.0), usable sectors from 2048 to 32734 (the last 33 sectors hold the backup copy), the backup header at the last sector, 128 entries of 128 bytes at LBA 2. The two partitions have GUID types: `c12a7328-f81f-11d2-ba4b-00a0c93ec93b` is the **EFI System Partition**, the one UEFI firmware reads (below); `0fc63daf-8483-4772-8e79-3d69d8478480` is a Linux filesystem.

`diskinfo` agrees with `sfdisk -d` on every number (the exercises check it); having a second implementation to compare with is how you trust a parser.

## 16.4 UEFI boot

**UEFI** (Unified Extensible Firmware Interface) replaced the BIOS on PCs. It is a different contract:

- The firmware starts the processor in **64-bit mode with paging on**, with a console, memory services and file-system drivers: a boot program does not have to switch modes (Chapter 17 compares the two paths).
- It does not read a boot sector. It reads **boot entries** (stored in firmware variables) that name a file on a partition, and **the file is a PE32+ executable** (Book 2 Chapter 16): a UEFI application.
- The partition is the **EFI System Partition** (ESP, the GPT type above), formatted FAT. When no entry is configured, the firmware looks for the **removable-media fallback** path `\EFI\BOOT\BOOT{machine type short-name}.EFI`: `BOOTx64.EFI` for x86-64 (FAT names are case-insensitive, so the usual spelling `BOOTX64.EFI` is the same file) and `BOOTAA64.EFI` for 64-bit ARM (the specification's Table 3.4, page 169 of the cached PDF).

```text
 UEFI firmware (OVMF in QEMU)
   |
   |  boot manager: walk the boot order  ->  find the ESP (GPT type c12a7328-...)
   |                                         mount its FAT file system
   |                                         load \EFI\BOOT\BOOTX64.EFI  (a PE32+ file)
   v
 call its entry point with (ImageHandle, SystemTable)       <- the application runs in long mode
   |
   |  the application uses Boot Services (memory map, files, console...),
   |  then either returns to the firmware or calls ExitBootServices and keeps the machine
```

A UEFI application in Zig is a `main` function with a different target (`x86_64-uefi`; the build file shows it in Chapter 17). Here is the smallest:

<!-- listing: src/efi_hello.zig:5-9 -->
```zig
pub fn main() uefi.Status {
    const out = uefi.system_table.con_out.?;
    _ = out.outputString(std.unicode.utf8ToUtf16LeStringLiteral("uefi: the firmware ran this program\r\n")) catch return .aborted;
    uefi.system_table.runtime_services.resetSystem(.shutdown, .success, null);
}
```

`uefi_boot.py` puts the file at `EFI/BOOT/BOOTX64.EFI` of a directory that QEMU presents as a FAT disk (`-drive file=fat:rw:DIR`: no mkfs, no mount), and boots the OVMF firmware with the console on the serial port:

<!-- run: python3 -I uefi_boot.py zig-out/bin/bootx64.efi -->
```console
$ python3 -I uefi_boot.py zig-out/bin/bootx64.efi
BdsDxe: loading Boot0002 "UEFI QEMU HARDDISK QM00001 " from PciRoot(0x0)/Pci(0x1F,0x2)/Sata(0x0,0xFFFF,0x0)
BdsDxe: starting Boot0002 "UEFI QEMU HARDDISK QM00001 " from PciRoot(0x0)/Pci(0x1F,0x2)/Sata(0x0,0xFFFF,0x0)
uefi: the firmware ran this program
```

The first two lines are the firmware's **boot manager** speaking: it tried the boot option `Boot0002` (the virtual SATA disk) and started it (the name and device path are OVMF's). The third line is our program. The file is 2.5 KB:

<!-- run: ls -l zig-out/bin/bootx64.efi | awk '{print $5}'; file zig-out/bin/bootx64.efi | sed 's/, [0-9]* sections//' -->
```console
$ ls -l zig-out/bin/bootx64.efi | awk '{print $5}'; file zig-out/bin/bootx64.efi | sed 's/, [0-9]* sections//'
2560
zig-out/bin/bootx64.efi: PE32+ executable for EFI (application), x86-64
```

> **Look it up.** The UEFI specification (cached: [`uefi-2.11.pdf`](../../../reference/manuals/vendor/uefi-2.11.pdf)): the boot manager, the boot variables (`BootOrder`, `Boot####`) and the GPT. The fallback file names are in Table 3.4 (page 169 of the cached PDF).

## 16.5 Boot loaders

Neither firmware loads a kernel directly in practice. The firmware knows how to read **one sector** (BIOS) or **one file from the ESP** (UEFI), and a kernel needs much more: parameters (the command line), a memory map, possibly an initial RAM filesystem, and a processor in a state the kernel expects. A **boot loader** is the program that does that work. It is usually written in **stages**: the first is tiny and only loads the second, which has room to read file systems, show a menu and load the kernel. This is the shape that you build in Chapter 17: a 512-byte boot sector, an entry stub that gets to 64-bit mode and asks the BIOS for the memory map, and a loader in Zig that parses the kernel's ELF file.

What a loader hands to a kernel is a **contract**: for Linux it is the Linux boot protocol (a documented structure the loader fills in), for the kernel of Chapter 17 it is one structure of our own definition. Whichever, the pieces are the same: where the kernel's code is, the memory map, the command line, optional extras like an initramfs.

## 16.6 The kernel, the initial RAM filesystem, and the first user program

A kernel cannot mount the real root file system until it has a driver for the disk it is on, and the driver might be a file on that disk. The classic answer is the **initial RAM filesystem (initramfs)**: an archive that the boot loader loads into memory next to the kernel. The kernel unpacks it into a RAM-backed file system and runs `/init` from it as **process 1**. On a general-purpose machine `/init` loads the needed drivers, mounts the real root and hands over (`switch_root`). On an embedded system it may be the whole user space.

```text
 boot loader loads two files:           the kernel:
   vmlinuz  (the kernel)                 1. initializes memory, processors, interrupts, drivers it has built in
   initrd   (cpio archive, gzip'd)       2. unpacks the archive into a RAM filesystem (rootfs)
        |                                3. runs /init from it:  pid 1, user mode, ring 3
        v                                4. /init does its work; when it is done, the system stops or hands over
   +-----------------+
   | /init           |  <- the first user program: this chapter's is written in Zig
   +-----------------+
```

The kernel image of Ubuntu is not readable by ordinary users (`/boot/vmlinuz-*` is mode 600), so this lab needs a copy; the script says how. Everything else is built here: a static Linux program in Zig (no libc at all: it talks to the kernel with raw system calls) packed into an archive. `/init` prints a line, mounts `/proc` to read the kernel command line, and powers the machine off:

<!-- listing: src/init.zig:13-31 -->
```zig
pub fn main() noreturn {
    say("init: hello from user space, pid {d}\n", .{linux.getpid()});

    // what the boot loader handed the kernel: /proc/cmdline (mount /proc first: nothing is mounted yet)
    _ = linux.mkdir("/proc", 0o555);
    const rc = linux.mount("proc", "/proc", "proc", 0, 0);
    say("init: mount /proc -> {d}\n", .{@as(isize, @bitCast(rc))});
    const fd = linux.open("/proc/cmdline", .{ .ACCMODE = .RDONLY }, 0);
    if (@as(isize, @bitCast(fd)) >= 0) {
        var buf: [256]u8 = undefined;
        const n = linux.read(@intCast(fd), &buf, buf.len);
        const line = std.mem.trimEnd(u8, buf[0..n], "\n");
        say("init: kernel command line: {s}\n", .{line});
    }

    say("init: powering off\n", .{});
    _ = linux.reboot(.MAGIC1, .MAGIC2, .POWER_OFF, null);
    while (true) {}
}
```

`std.os.linux` is the Zig standard library's thin layer over the Linux system calls (`write`, `mkdir`, `mount`, `open`, `read`, `reboot`: no libc involved). The program is a few kilobytes:

<!-- run: ls -l zig-out/bin/init | awk '{print $5}'; gzip -dc out/initramfs.cpio.gz | cpio -tv 2>/dev/null | awk '{print $5, $NF}' -->
```console
$ ls -l zig-out/bin/init | awk '{print $5}'; gzip -dc out/initramfs.cpio.gz | cpio -tv 2>/dev/null | awk '{print $5, $NF}'
4912
4912 init
```

The archive (`mkinitramfs.sh`) holds exactly one file. To boot: `qemu-system-x86_64 -kernel KERNEL -initrd out/initramfs.cpio.gz -append "console=ttyS0 quiet panic=-1 rdinit=/init"`; `-kernel` and `-initrd` make QEMU act as the boot loader, using the Linux boot protocol, so no disk image is needed. `console=ttyS0` sends the kernel's console to the serial port, `rdinit=/init` names the first program, and `panic=-1` reboots at once on a panic (together with `-no-reboot`, QEMU exits instead of looping).

<!-- run: ./initramfs.sh 2>/dev/null -->
```console
$ ./initramfs.sh 2>/dev/null
init: hello from user space, pid 1
init: mount /proc -> 0
init: kernel command line: console=ttyS0 quiet panic=-1 rdinit=/init
init: powering off
```

These four lines were printed by our program, running as process 1 of a real Linux kernel; the kernel's own messages (hundreds of lines, with times and version numbers that vary) are filtered out. `pid 1` is not a coincidence: it is the first user process. `mount /proc -> 0` is the system call's return value (0 = success). The command line shown is the one the loader (here, QEMU) passed in: **boot information passing** in its most familiar form.

When the kernel image is not readable (the default on Ubuntu), `initramfs.sh` prints a **stored transcript** of a real run (`transcripts/initramfs.txt`, made with Linux 7.0.0-43 on this machine) and says so on its standard error; to run it for real: `sudo install -m 644 /boot/vmlinuz-$(uname -r) ~/vmlinuz; KERNEL=~/vmlinuz ./initramfs.sh`. The four lines do not depend on the kernel version.

## 16.7 QEMU as a boot-process microscope

Everything in this chapter was looked at from outside the guest. The tools:

| What you want | QEMU option | Used above |
|---|---|---|
| See what the guest writes to its first serial port | `-serial stdio` (or `file:PATH`) | §16.2, §16.4, §16.6 |
| Stop before the first instruction; attach a debugger | `-S -gdb tcp:127.0.0.1:PORT` | §16.1, §16.2 |
| Read the firmware's own debug log | `-chardev file,id=d,path=LOG -device isa-debugcon,iobase=0x402,chardev=d` | §16.2 |
| Let the guest end the emulator and report a result | `-device isa-debug-exit,iobase=0xf4,iosize=0x04` | §16.2 (status = (value << 1) \| 1) |
| Act as the boot loader for a Linux kernel | `-kernel`, `-initrd`, `-append` | §16.6 |
| Present a directory as a FAT disk (a UEFI ESP) | `-drive file=fat:rw:DIR,format=raw` | §16.4 |
| Never modify a disk image | `-drive ...,snapshot=on` | all |
| Same behaviour on every machine | `-accel tcg` (software emulation) | all |
| Log exceptions and interrupts, from outside | `-d int -D FILE` | Chapter 18 |

One caution, found while writing this chapter: KVM acceleration makes the machine slightly different (for example, the BIOS memory map has one more entry), so the tests of this book use `-accel tcg`.

## 16.8 What this chapter does not cover

- **Secure Boot and measured boot.** UEFI firmware can verify a signature on every program it starts, and a TPM can record hashes of each stage: a whole security discipline that this book does not teach.
- **Other architectures.** Book 1 Chapters 29 and 30 show an AVR microcontroller (which boots by running from reset in flash) and RISC-V under QEMU (an OpenSBI firmware, then your program); ARM boards use yet other flows (boot ROM, then stages from SD or flash, then a device tree).
- **Real hardware quirks.** Real BIOSes differ (boot drive numbers, USB emulation, A20 handling), and real UEFI firmware has hundreds of options; QEMU's two firmwares are the cleanest implementations of each.
- **Coreboot, U-Boot, GRUB, systemd-boot:** real boot loaders. Chapter 17 builds a minimal one so that their sources become readable.

## 16.9 Guided exercises

Solutions are in [`exercises/solutions/ch16`](../../exercises/solutions/ch16/); `check_ch16.py` re-runs each one.

**Exercise 1: the reset vector.** Using `reset.gdb` as a start, decode the five bytes at `0xfffffff0` with `objdump -D -b binary -m i8086 -M intel`, and compute the linear address the jump lands on.

**Exercise 2: the boot sector as the BIOS leaves it.** Stop at `0x7c00` and report `cs`, `rip`, `dl` and the first eight bytes. Why must a boot sector save `dl` before calling the BIOS?

**Exercise 3: no signature.** Change the last byte of `hello.bin` to `00` and read the BIOS log. What does SeaBIOS say, which lines are missing, and why does the machine never exit by itself?

**Exercise 4: a third table.** Create an MBR image with three partitions with `sfdisk` (one of type `82`, one bootable), and compare `diskinfo` with `sfdisk -d`.

**Exercise 5: protective?** Add a function `isProtective(Mbr) bool` for `parts.zig` with unit tests: true for a lone `0xEE` entry, false for an ordinary table, false for `0xEE` plus another entry, false without the signature.

**Exercise 6: inside the initramfs.** List the contents of `out/initramfs.cpio.gz` without extracting it. What is its structure (one file, which size)?

## 16.10 Independent challenge, documentation exercise

**Challenge: the mystery image.** `out/mystery.img` came from somewhere. Find out: which firmware can boot it, what a BIOS does with it (run it), which partitions a UEFI firmware would see, and what is unusual about sector 0. Write down the commands you used.

**Documentation exercise.** Find the processor's reset state in Intel's manual (Table 12-1 of the cached SDM) and compare `EIP`, `CS` selector and `CS` base with what gdb shows in §16.1. Which of the three can gdb *not* show you directly, and how did the experiment still confirm it?

## 16.11 Summary

- The processor's first instruction is fetched from a fixed address (`0xFFFFFFF0` on x86); the platform maps firmware there, and the first instruction is a jump into it.
- A BIOS reads sector 0 of the boot disk, checks `55 AA`, copies it to `0x7C00`, passes the boot drive in `dl`, and jumps in 16-bit mode. A UEFI firmware reads a PE32+ file from the EFI System Partition and starts it in 64-bit mode.
- MBR and GPT are two ways to describe partitions; a GPT disk has a protective MBR, and that sector may also hold boot code.
- Boot loaders exist because neither firmware loads a kernel: they bridge the firmware's contract and the kernel's, and pass a command line and a memory map.
- Linux's first user process, `/init`, comes from an initial RAM filesystem: a compressed cpio archive. A program of a few kilobytes, written in Zig without libc, is enough.
- QEMU can freeze a machine, attach a debugger, show the firmware's log and end itself with a status: the tools for the rest of Part IV.

## 16.12 What to carry forward

- `qemu_lab.py` (boot, gdb, BIOS log) and the serial/debug-exit ports are reused in [Chapter 17](../17-building-a-bootloader/README.md) and Chapter 18.
- **Zig 0.17.1 facts recorded here:** the UEFI entry point is `pub fn main() uefi.Status` (the glue in `std.start` stores the System Table in `std.os.uefi.system_table`); a static Linux program with no libc uses `std.os.linux` (`write`, `mount`, `reboot`...) and `main() noreturn`; `[_]u8{0} ** n` is no longer valid (use `@splat`); `std.Io.Dir.cwd().openFile(io, path, .{})` and `file.readPositionalAll(io, buf, offset)` read files (the `io` value comes from `std.process.Init`).
