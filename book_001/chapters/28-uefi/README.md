# Chapter 28 — UEFI: A Modern Firmware Application

**Prerequisites:** Chapter 27 (what runs before an operating system, and how to test a program that has no operating system), Chapter 25 (§25.1 and §25.3: a calling convention is a contract, and the 16-byte stack rule; §25.13 meets the Microsoft convention and PE/COFF in an optional Windows project, which this chapter does not need), and Chapter 24 (what a linker does and what an executable file is). This is the second of the short **capstone** chapters. Like Chapter 27 it gives fewer instructions than the earlier chapters and expects more reading of documentation: the UEFI specification, the PE format, and QEMU's manual.

**By the end of this chapter you can:**
- Explain what UEFI is, how it differs from the BIOS of Chapter 27, and why a program that runs on it is **not** "bare metal".
- Build a **UEFI application**: a PE32+ file that the firmware loads from a FAT partition and calls as a function.
- Call the firmware's services with the **Microsoft x64 calling convention**, and say what differs from the System V convention of Chapter 25 (the shadow space, the registers, who owns `rdi` and `rsi`).
- Follow the **System Table** to the console, the clock, the memory map and the reset call, and print with UCS-2 strings.
- Run the program in QEMU with OVMF firmware and test it by typing into the serial port and reading what it prints.
- Read the firmware's own report when a program faults.

This chapter does not write a boot loader or an operating system, and it does not touch real hardware. Everything here ran in QEMU, under the OVMF firmware of the Ubuntu package `ovmf`. What I could **not** test is in §28.9.

<!-- diagrams: 6 -->

## 28.1 What runs first, again

Chapter 27 followed the PC from the power button to a 512-byte sector at `0x7C00`. The BIOS has one idea of a boot: read the first sector of a disk and jump to it, in 16-bit real mode, with the BIOS's interrupts as the only services.

**UEFI** (Unified Extensible Firmware Interface) is the firmware that replaced it. It starts the processor in 64-bit mode (on a 64-bit PC), has already set up memory and a console, understands a **file system** (FAT), and loads a **program file** by name rather than a sector by position. The program is given a table of functions to call. UEFI is a specification (uefi.org); the implementation on a PC is a vendor's, and the one in QEMU is **OVMF**, built from the open-source EDK II project.

```text
   BIOS (Chapter 27)                              UEFI (this chapter)
   -----------------                              -------------------
   power on                                       power on
     |                                              |
   firmware tests and starts hardware             phases SEC, PEI, DXE: memory, drivers, console
     |                                              |
   read sector 0 of the boot disk                 boot manager (BDS): read the boot entries, or
     |   (512 bytes, ends in 55 AA)                |  look for \EFI\BOOT\BOOTX64.EFI on a FAT disk
   jump to 0x7C00, in 16-bit real mode            load that PE file, call efi_main(image, table)
     |                                              |   in 64-bit mode, with a table of services
   your code: INT 10h, INT 16h, INT 13h           your code: ConOut->OutputString, ConIn, ...
     |                                              |
   nothing to return to                           return (or Exit or ResetSystem): firmware goes on
```

The three-letter phases are from the Platform Initialization specification, a companion of UEFI, and the book does not need them again: by the time `efi_main` runs, they are over.

> **Look it up.** The UEFI specification is published at [uefi.org/specifications](https://uefi.org/specifications): *UEFI Specification*, the chapters *Protocols: Console Support* (§12 in the versions I know), *Boot Services* and *Runtime Services*, and the appendix of status codes. The OVMF firmware is part of [EDK II](https://github.com/tianocore/edk2), in `OvmfPkg`. I cite chapters by name below, because the numbers shift between editions.

## 28.2 A UEFI application is a Windows-format file

The firmware loads files in **PE32+**: the 64-bit version of Microsoft's Portable Executable format, the one Windows uses. (Chapter 24's ELF files are the Linux equivalent.) UEFI chose it long ago, and a UEFI application is a PE32+ file with the *subsystem* number 10, "EFI application". The firmware does not look at the name; on a disk with no boot entry it looks for the fixed path `\EFI\BOOT\BOOTX64.EFI` on a FAT partition (`BOOTAA64.EFI` on 64-bit ARM).

The tools are ones we have used. `llvm-mc` can write the object format of Windows (`COFF`), and GNU `ld` has a PE linker mode:

```console
$ llvm-mc -filetype=obj -triple=x86_64-pc-windows-msvc -o hello.o hello.asm
$ ld -m i386pep --subsystem 10 -e efi_main -o hello.efi hello.o
```

`-m i386pep` selects "PE, 64-bit" (the odd name is historical), `--subsystem 10` writes the subsystem number, and `-e efi_main` names the entry point (there is no `_start`: nobody sets up a process, the firmware calls a function). Here is the whole program. The firmware calls `efi_main` with two arguments, and the rest of the chapter is about what to do with them.

<!-- listing: hello.asm:8-18 -->
```asm
efi_main:
    sub   rsp, 40                   # 32 bytes of shadow space for the callee, and 8 more: rsp was 8 mod 16 at entry (the return address)
    mov   rcx, [rdx + 64]           # SystemTable->ConOut: an EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *
    lea   rdx, [rip + msg]          # second argument: the string
    call  [rcx + 8]                 # ConOut->OutputString(ConOut, msg): the first argument is the protocol itself, like 'this'
    xor   eax, eax                  # return EFI_SUCCESS (0)
    add   rsp, 40
    ret

.section .rdata,"dr"
msg: .short 'H','e','l','l','o',',',' ','f','i','r','m','w','a','r','e','!',13,10,0   # UCS-2: 16 bits per character, CR LF, then 0
```

Eleven lines, and every line has something to learn: the next three sections take them apart. First, the file. `make show` prints the parts of the PE headers that matter:

<!-- run: make -s show -->
```console
$ make show
Magic			020b	(PE32+)
AddressOfEntryPoint	0000000000001000
ImageBase		0000000140000000
SectionAlignment	00001000
FileAlignment		00000200
SizeOfImage		00004000
SizeOfHeaders		00000400
Subsystem		0000000a	(EFI application)
Idx Name          Size      VMA               LMA               File off  Algn
  0 .text         00000020  0000000140001000  0000000140001000  00000400  2**4
                  CONTENTS, ALLOC, LOAD, READONLY, CODE
  1 .rdata        00000048  0000000140002000  0000000140002000  00000600  2**4
                  CONTENTS, ALLOC, LOAD, READONLY, DATA
  2 .idata        00000018  0000000140003000  0000000140003000  00000800  2**2
                  CONTENTS, ALLOC, LOAD, READONLY, DATA
```

The code is <!-- expect: objdump -h hello.efi => 00000020 -->32 bytes (`0x20`) and the whole file is <!-- expect: wc -c < hello.efi => 4464 -->4464 bytes, nearly all of it headers and padding: sections are aligned to 512 bytes in the file and to a 4096-byte page in memory (`FileAlignment`, `SectionAlignment`). The picture of the file:

```text
 file offset
 0x000  +---------------------------------+
        | "MZ" and a DOS stub             |   kept for history; at 0x3C: e_lfanew = 0x80
 0x080  +---------------------------------+
        | "PE\0\0"                        |   the PE signature
        | COFF header                     |   machine 0x8664 (x86-64), number of sections, ...
        | Optional header (PE32+)         |   Magic 0x20B, AddressOfEntryPoint 0x1000, ImageBase,
        |                                 |   Subsystem 10, alignments, sizes ...
        | Section table                   |   40 bytes per section: name, size, RVA, offset
 0x400  +---------------------------------+  <- SizeOfHeaders
        | .text    32 bytes of code       |   RVA 0x1000: the entry point is its first byte
 0x600  +---------------------------------+
        | .rdata   the UCS-2 string       |   RVA 0x2000
 0x800  +---------------------------------+
        | .idata   (an empty import table)|   RVA 0x3000
        +---------------------------------+
 In memory each section starts on a 4096-byte boundary, at ImageBase + RVA if loaded where linked.
```

Three numbers are worth checking by hand with `xxd`, the way Chapter 3 read bytes: <!-- expect: xxd -l 2 hello.efi => 4d5a -->the file starts with `MZ` (`4d5a`), <!-- expect: xxd -s 0x3c -l 4 hello.efi => 8000 0000 -->the four bytes at offset `0x3C` are `8000 0000` in the dump (little-endian 0x80: where the PE headers begin), and <!-- expect: xxd -s 0x80 -l 4 hello.efi => 5045 0000 -->at `0x80` are the letters `PE` and two zero bytes (`5045 0000`).

**`ImageBase` is `0x140000000`, but our code does not care where it is loaded.** The firmware loads the file wherever it has room and the program works, because it uses only `[rip + label]` addresses and never stores one. A program that kept an absolute address (a pointer in its data) would need a *relocation table* (a `.reloc` section, which tells the loader what to patch), and none of ours has one. Chapter 24 §24.5 showed the same idea for ELF (`[rip + x]` against an absolute `[x]`).

## 28.3 The Microsoft x64 calling convention

The firmware is written in C and compiled for the Microsoft convention, so that is what `efi_main` is called with and what every firmware function expects. Chapter 25 used System V. Here are the two side by side (Appendix C has the System V half):

| | System V (Linux, Chapter 25) | Microsoft x64 (UEFI, Windows) |
|---|---|---|
| Integer arguments | `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` | **`rcx`, `rdx`, `r8`, `r9`** |
| More arguments | on the stack | on the stack, **above 32 bytes of shadow space** |
| Result | `rax` | `rax` |
| The caller reserves... | nothing extra | **32 bytes ("shadow space") at the bottom of its frame, for the callee** |
| Callee-saved (the callee must preserve) | `rbx`, `rbp`, `r12`–`r15` | `rbx`, `rbp`, **`rdi`, `rsi`**, `r12`–`r15` |
| Stack at the `call` instruction | `rsp` a multiple of 16 | `rsp` a multiple of 16 |

**The shadow space.** The caller must leave 32 bytes of free stack at the bottom of its frame, right above the return address, *whether or not the callee has four arguments*. The callee may use them as scratch space (the original purpose was to store `rcx`, `rdx`, `r8`, `r9` where a debugger could see them). So a program that calls a function with one argument still does `sub rsp, 32` first. **`rdi` and `rsi` are callee-saved here**, the opposite of System V: a function that wants them must save them. Both rules explain why the code of this chapter's library starts with `push`es.

**Alignment.** Chapter 25 §25.3 explained the 16-byte rule: `rsp` must be a multiple of 16 *at the `call`*, so just after it, at the callee's entry, `rsp` is 8 more than a multiple of 16 (the return address). So the 40 in `sub rsp, 40` is 32 (shadow space) plus 8 (to get back to a multiple of 16). Here is a function that calls a firmware function with **five** arguments, at the moment of the call:

```text
   higher addresses
   +----------------------------+
   |  return address into the   |   <- pushed by the firmware's call; rsp was 8 mod 16 here
   |  firmware                  |
   +----------------------------+
   |  (8 bytes: alignment)      |   \
   +----------------------------+    |  sub rsp, 40  (with pushes of saved registers the amount
   |  5th argument              |    |  differs; the total must leave rsp a multiple of 16)
   |  [rsp + 32]                |   /
   +----------------------------+
   |  shadow space for rcx      |   [rsp + 24]
   |  shadow space for rdx      |   [rsp + 16]      the callee may write here, so it must be
   |  shadow space for r8       |   [rsp + 8]       memory the caller does not use
   |  shadow space for r9       |   [rsp]           <-- rsp at the call: a multiple of 16
   +----------------------------+
   |  return address (call)     |   <- pushed by the call: 5th argument = [rsp + 40] in the callee
   +----------------------------+
   lower addresses
```

The fifth argument is therefore at `[rsp + 32]` for the caller and `[rsp + 40]` for the callee (exercise 5 writes the callee). The memory map call of §28.6 has exactly five arguments.

**Return values.** Every firmware function returns an `EFI_STATUS` in `rax`: 0 is success, a number with the **top bit set** is an error (`0x8000000000000005` is "buffer too small"), and small positive numbers are warnings.

> **Look it up.** Microsoft's documentation of the x64 calling convention (*x64 calling convention* on learn.microsoft.com) and the *Calling Conventions* appendix of the UEFI specification, which says "UEFI uses the Microsoft x64 convention" in its own words. Appendix C of this book compares the two. Which registers does the UEFI specification say a function **may** change?

## 28.4 The firmware's tables

`efi_main(EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable)` receives its two arguments in `rcx` and `rdx`. The **handle** is an opaque number the firmware uses to name our program (we never need it here). The **System Table** is the way to everything else: a structure in memory holding pointers to the console, the services, and some facts about the firmware. Every pointer is followed by the same rule as in Chapter 12: a field is at a known offset.

```text
   rdx = SystemTable
   +--------------------+
   | Hdr (24 bytes)     |   Signature "IBI SYST", Revision, HeaderSize, CRC32
   | FirmwareVendor     |  +24 ---> a UCS-2 string:  "Ubuntu distribution of EDK II"
   | FirmwareRevision   |  +32      (UINT32)
   | ConsoleInHandle    |  +40
   | ConIn              |  +48 ---> INPUT_PROTOCOL { Reset, ReadKeyStroke, WaitForKey }
   | ConsoleOutHandle   |  +56
   | ConOut             |  +64 ---+  (hello.asm: mov rcx, [rdx + 64])
   | StandardErrorHandle|  +72    |
   | StdErr             |  +80    |      EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL
   | RuntimeServices    |  +88 -> |      +--------------------+
   | BootServices       |  +96    +--->  | Reset              |  +0
   | ...                |         |      | OutputString       |  +8  <--  call [rcx + 8]
   +--------------------+         |      | TestString         |  +16
                                  |      | ...SetAttribute +40, ClearScreen +48 ...
                                  |      +--------------------+
   Every function in a protocol takes the protocol pointer as its FIRST argument (rcx): "this".
```

That is the whole style of UEFI: **a protocol is a structure of function pointers**, and a call is `call [rcx + offset]` with `rcx` pointing at the structure. In C it is written `ConOut->OutputString(ConOut, string)`. This is the closest thing in the book to a C++ virtual call, and to Zig's and Rust's interface objects: a table of function pointers beside the data they work on.

**UCS-2.** The strings are not ASCII, and not UTF-8: every character is 16 bits (UCS-2, the part of Unicode that fits in 16 bits), and a string ends with a 16-bit 0. The assembler's `.short` writes 16-bit values, as in `msg` above. A line ends with **CR LF** (13, 10): the console is a terminal, and a bare LF only moves down.

```text
   our source (ASCII, 1 byte per character)      what OutputString wants (UCS-2, 2 bytes each)

   "Hi\n"   48 69 0A 00                      ->   48 00  69 00  0D 00  0A 00  00 00
                                                    'H'    'i'    CR     LF     end
   puta: movzx eax, byte [rsi] ... mov [rdi], ax      a '\n' also writes a CR (0D 00) before the LF
```

The file [`uefi.inc`](uefi.inc) holds what every program here shares: the offsets as `.equ` names (`ST_CONOUT`, `OUT_OUTPUT_STRING`, ...), and a few routines. `puta` takes an **ASCII** string (so that our source is readable), converts a piece at a time into a 16-bit buffer on the stack (turning each `\n` into CR LF), and prints it; `put_ucs` prints a string the firmware gave us as it is; `put_dec`, `put_hex` and `put_dec2` print numbers; `put_char` echoes a key; `wait_key` waits for a key; `power_off` calls `ResetSystem`. Read it: each routine is short and has a comment saying what it changes, as Chapter 9 taught.

## 28.5 Running it, and testing it

QEMU can run the PC, and **OVMF** is the UEFI firmware for it (the Ubuntu package `ovmf` puts it in `/usr/share/OVMF/`). Three things must be arranged:

- **The disk.** The firmware needs a FAT disk with `\EFI\BOOT\BOOTX64.EFI`. QEMU can make one from a directory on the fly: `-drive file=fat:rw:esp,format=raw` shows the directory `esp` as a FAT disk to the guest, so there is nothing to format or mount.
- **The firmware.** OVMF comes as two files: the code (read only) and a store for its variables (read-write: a copy for each run).
- **The console.** `-serial stdio -display none` sends the firmware's text console to our terminal. The program's output arrives as bytes on standard output and what we type is what the program's `ConIn` reads. There is no screen to read back: this is easier than Chapter 27's `pmemsave` of video memory.

```text
   +-----------------------+       +----------------------------------------------+
   |  qemu_uefi.py         |       |  QEMU                                        |
   |  (the test)           |       |    +--------------+      +-----------------+ |
   |                       | keys  |    | OVMF         |      | BOOTX64.EFI     | |
   |  writes keys   -------+-----> |    | firmware     | ---> | (our program)   | |
   |  reads output  <------+------ |    | ConIn/ConOut |      | efi_main(...)   | |
   +-----------------------+serial |    +--------------+      +-----------------+ |
                                   |           FAT disk made from a directory     |
                                   +----------------------------------------------+
```

[`qemu_uefi.py`](qemu_uefi.py) does all of it: it makes the directory, starts QEMU (with KVM if the machine allows it: a second or two per run), waits for the text it was told to wait for before it types a key, strips the terminal's control sequences from the output, and cuts away what the firmware prints before and after the program. Use it as a command: `python3 -I qemu_uefi.py PROGRAM.efi`. The first program:

<!-- run: python3 -I qemu_uefi.py hello.efi -->
```console
$ python3 -I qemu_uefi.py hello.efi
Hello, firmware!
```

**To run one by hand** in a terminal, `make run-modifier` starts QEMU with the firmware's console on your terminal. Ctrl-A, then X, leaves QEMU. (The firmware's boot messages scroll first.)

## 28.6 The program: what the firmware knows

File: [`info.asm`](info.asm). A firmware-information utility, the first program that uses the tables rather than one string: it prints the firmware's vendor, revision and UEFI version from the System Table, then asks the **memory map** (what is each region of RAM used for?) and summarizes it, waits for a key, and powers off. Output from this machine:

<!-- run: python3 -I qemu_uefi.py info.efi "Press any key:: " -->
```console
$ python3 -I qemu_uefi.py info.efi "Press any key:: "
UEFI information
Firmware vendor:   Ubuntu distribution of EDK II
Firmware revision: 0x10000
UEFI revision:     2.7.0

Memory map: 118 descriptors of 48 bytes
Reserved            4 regions, 3211396 pages
LoaderCode          1 regions, 10 pages
BootServicesCode    41 regions, 800 pages
BootServicesData    49 regions, 9926 pages
RuntimeServicesCode 1 regions, 256 pages
RuntimeServicesData 3 regions, 581 pages
Conventional        12 regions, 53212 pages
ACPIReclaim         1 regions, 18 pages
ACPIMemoryNVS       5 regions, 509 pages
MemoryMappedIO      1 regions, 1024 pages
Usable memory (Conventional): 207 MiB

Press any key to power off.
```

(The second argument types a space after `Press any key` appears: the test waits for the text before typing, so the program is never given a key it did not ask for.) What the lines say:

- **The vendor** is a UCS-2 string the firmware owns; `put_ucs` hands it straight to `OutputString`. The revision `0x10000` is the firmware's own version number. The **UEFI revision** is the System Table's `Hdr.Revision`: the upper 16 bits are the major number and the lower 16 are `minor × 10 + patch`, so `0x0002 0046` is 2.7.0 (70 = 7 × 10 + 0). This OVMF implements UEFI 2.7.
- **The memory map** is an array of **descriptors**. `GetMemoryMap` returns them in a buffer *we* supply, and tells us (in `descriptor_size`) how big each one is: <!-- expect: python3 -I qemu_uefi.py info.efi "Press any key:: " => 118 descriptors of 48 bytes -->118 descriptors of 48 bytes here. The structure the specification names is smaller than that; **the stride is the size the firmware reports, never `sizeof`**, because a newer firmware may add fields at the end. Each descriptor starts with the memory **type**, and the pages are 4096 bytes:

```text
   one EFI_MEMORY_DESCRIPTOR (48 bytes on this firmware; the stride is the size it reports)
   +0       +4       +8                +16              +24              +32              +40
   +--------+--------+-----------------+----------------+----------------+----------------+
   | Type   | (pad)  | PhysicalStart   | VirtualStart   | NumberOfPages  | Attribute      |  ...
   | UINT32 |        | UINT64          | UINT64         | UINT64         | UINT64         |
   +--------+--------+-----------------+----------------+----------------+----------------+
   Types:  0 Reserved   1 LoaderCode   2 LoaderData   3 BootServicesCode   4 BootServicesData
           5 RuntimeServicesCode   6 RuntimeServicesData   7 Conventional   8 Unusable
           9 ACPIReclaim   10 ACPINVS   11 MMIO   12 MMIOPortSpace   13 PalCode   14 Persistent

   the walk in info.asm:   for each descriptor:  counts[type] += 1;   pages[type] += NumberOfPages
                           ptr += descriptor_size
```

- **Conventional** memory is what a program may use: 53,212 pages = 207 MiB of the 256 MiB the test gives the machine (`-m 256`); the firmware itself holds the **BootServices** regions (until the program calls `ExitBootServices`, a call this chapter does not make) and the **RuntimeServices** regions (which stay after it).
- **"Reserved: 3,211,396 pages"** is 12 GiB, on a machine with 256 MiB of RAM. These are not RAM: the descriptors with this type include address ranges the firmware sets aside (I believe the 64-bit window for PCI devices, but I did not investigate). It is the reason the program prints "usable" rather than a grand total: adding every type would claim 12.5 GiB.

**GetMemoryMap has five arguments**, so the call is the one the stack picture in §28.3 drew: the first four in registers, the fifth on the stack at `[rsp + 32]`:

<!-- listing: info.asm:100-110 -->
```asm
    # GetMemoryMap(&size, buffer, &key, &descriptor_size, &version): FIVE arguments, so the fifth goes on the stack above the shadow space
    mov   qword ptr [rip + msize], 16384
    lea   rcx, [rip + msize]
    lea   rdx, [rip + mapbuf]
    lea   r8, [rip + mkey]
    lea   r9, [rip + dsize]
    lea   rax, [rip + dver]
    mov   [rsp + 32], rax           # the fifth argument: at rsp + 32, right above the shadow space
    mov   rax, [rip + bs]
    call  [rax + BS_GET_MEMORY_MAP]
    test  rax, rax
```

The buffer is 16,384 bytes. The map here is <!-- expect: python3 -I qemu_uefi.py info.efi "Press any key:: " => 118 descriptors -->118 × 48 = 5,664 bytes; and a map that did not fit would make the call return `EFI_BUFFER_TOO_SMALL` with the size needed (documentation exercise 1 tries it with a size of 0).

**The same on another machine** would give other numbers (the type counts depend on the firmware and the hardware), but the same *shape*. The test (`check_uefi.py`) checks the shape, plus one fact that must hold: the program's usable memory with `-m 512` is about 256 MiB more than with `-m 256`.

## 28.7 The program: OSE modifiers on top of firmware

File: [`modifier.asm`](modifier.asm). It is Chapter 27's `boot_modifier` again, and **the same rule**, as a UEFI application. Type a score, press Enter, read the modifier. `q` quits (and powers off).

<!-- run: python3 -I qemu_uefi.py modifier.efi "Score (3-18, q quits)::12\r" "Score (3-18, q quits)::2\r" "Score (3-18, q quits)::17\r" "Score (3-18, q quits)::q" -->
```console
$ python3 -I qemu_uefi.py modifier.efi "Score (3-18, q quits)::12\r" "Score (3-18, q quits)::2\r" "Score (3-18, q quits)::17\r" "Score (3-18, q quits)::q"
OSE ability modifier - UEFI edition
Score (3-18, q quits): 12
Modifier: 0
Score (3-18, q quits): 2
Score must be 3 to 18.
Score (3-18, q quits): 17
Modifier: +1
Score (3-18, q quits): Bye.
```

The shape is Chapter 6's loop and Chapter 10's input handling, with the differences that the firmware makes:

- **Reading a key is two calls.** `ConIn->WaitForKey` is not a function but an **event**; `BootServices->WaitForEvent(1, &event, &index)` blocks until a key is ready, and then `ConIn->ReadKeyStroke(ConIn, &key)` fills a 4-byte `EFI_INPUT_KEY { UINT16 ScanCode; CHAR16 UnicodeChar; }`. `wait_key` in `uefi.inc` does both. There is no polling and no interrupt to set up: the firmware does it.
```text
   a key press on the serial line  ->  firmware's terminal driver  ->  ConIn
   wait_key:  BootServices->WaitForEvent(1, [ConIn->WaitForKey], &index)   waits for a key
              ConIn->ReadKeyStroke(ConIn, &key)  key = { ScanCode (2 bytes), UnicodeChar (2 bytes) }
      'a'            ->  ScanCode 0,  UnicodeChar 0x61
      Enter  (CR)    ->  ScanCode 0,  UnicodeChar 0x0D
      Backspace      ->  ScanCode 8,  UnicodeChar 0        (the surprise below)
```

- **Nothing is echoed.** The firmware gives us keys; showing them is our job (`put_char`), as it was with `INT 10h` in Chapter 27.
- **Enter is CR (13).** The console is a terminal, and a terminal's Enter key sends a carriage return.
- **Backspace is a *scan code*.** I expected character 8. The terminal sends byte `0x7F`, and OVMF turns it into a key with **no character** (`UnicodeChar` = 0) and the **scan code 8**, which the specification names `SCAN_DELETE`. The first version of `modifier.asm` ignored every key without a character, and Backspace did nothing; the test found it. `wait_key` therefore returns both the character (`eax`) and the scan code (`edx`), and `read_number` treats scan code 8 as Backspace (and character 8 too, for terminals that send it).
- **The registers are different.** `read_number` saves `rbx` and `rsi` because the Microsoft convention says they belong to the caller. Its comment lists what it changes, as in Chapter 27 §27.8, whose bug it avoids.

**The test.** [`check_uefi.py`](check_uefi.py) runs every score from 3 to 18 in one session and compares the answers with the rule; tries 2, 19, 0, 99 and an empty line; types `1x7` (the `x` is ignored: the answer is for 17); types `9`, Backspace, `3` (the answer is for 3, and the screen shows the erasing); types `123` (read as 12); and `q`. The test also checks itself: a second build, `modifier_bug.efi`, has one planted mistake (the boundary at 12 is `jl` instead of `jle`), and the same tests must report it. They do.

## 28.8 The bug: arguments in the wrong registers

The first thing every programmer who knows Chapter 25 does is write the call the System V way. The program in [`debugging/broken/28-sysv-registers/`](../../debugging/broken/28-sysv-registers/) loads `ConOut` into `rdi` and the string into `rsi`, and calls `OutputString`. Everything else is right: the shadow space, the alignment, the offsets. There is no operating system to kill it and no `strace`, but the firmware has something better: when a program faults, OVMF prints a **report of the exception** with every register, on the same serial line:

<!-- run: make -s -C ../../debugging/broken/28-sysv-registers run 2>&1 | head -2 -->
```console
$ make -C debugging/broken/28-sysv-registers run
!!!! X64 Exception Type - 0D(#GP - General Protection)  CPU Apic ID - 00000000 !!!!
ExceptionData - 0000000000000000
```

Read the report before you guess: a *general protection* fault, then `RIP`, the address of the faulting instruction, and the registers. The solution ([`debugging/solutions/28-sysv-registers/`](../../debugging/solutions/28-sysv-registers/)) shows how to find the cause from `RCX` and `RDX`: they still hold the two arguments that `efi_main` itself received, so `OutputString` was called with a handle for a table and a table for a string. The fix is two register names. Try to reason it out before you read it.

## 28.9 What this is not

A UEFI application is a program with **services**, not the whole machine. The firmware is still there (it is what we are calling), and the model is less "bare metal" than the BIOS of Chapter 27: you cannot change where the console goes, you do not own the interrupt table, and the memory map says that part of the RAM belongs to the firmware.

Two things this chapter leaves out on purpose:

- **`ExitBootServices`.** A real operating-system loader finishes by calling this: the boot services (the console, the memory allocator, events) disappear, the firmware's memory is released, and only the runtime services (the clock, variables, reset) remain. After it, you are as close to bare metal as UEFI lets you get, and with no console. I did not write that program.
- **Drivers, protocols you find by name, and the shell.** A real program locates a protocol with `LocateProtocol` or `HandleProtocol` (it asks by a 128-bit GUID) instead of following a fixed pointer in the System Table. The tables used here are the only ones the System Table hands us directly.

Things I **did not and could not test**:
- **Real hardware.** Everything ran in QEMU with OVMF. A different firmware (a laptop's, a server's) differs in details such as the memory map and the vendor string, and may differ in behavior the specification leaves open.
- **Secure Boot.** On a machine with Secure Boot enabled, the firmware refuses an application that is not signed with a trusted key; our `BOOTX64.EFI` is unsigned, and a machine with the default Microsoft keys would not run it unless Secure Boot were off. OVMF's default variable store in these runs had Secure Boot disabled. I did not test with it on.
- **Other architectures.** UEFI exists for 32-bit x86 (with a different convention), 64-bit ARM and RISC-V; this chapter is x86-64 only.

## 28.10 Guided exercises

Solutions are in `exercises/solutions/ch28/` (`python3 -I check_ch28.py` builds and runs all of them in QEMU).

1. **Colour.** Print `yellow on blue` using `ConOut->SetAttribute(ConOut, attribute)` (foreground in bits 0–3, background in bits 4–6: yellow is 0xE, blue is 1), then **restore** the attribute to light gray on black (0x07) before the program returns. Why must it restore it? Where do you see the colour, when the console is the serial port? (Look at the bytes the program writes: the test does.)
2. **The clock.** Print the date and time from `RuntimeServices->GetTime(&time, NULL)`. `EFI_TIME` is 16 bytes (`Year` is a 16-bit number at offset 0; `Month`, `Day`, `Hour`, `Minute`, `Second` are one byte each at offsets 2 to 6). What clock does the guest read, and why does the answer agree with your computer's UTC clock rather than your local time?
3. **The largest region.** Find the largest Conventional region in the memory map and print its start and size. Walk the map with the stride the firmware reports.
4. **Leaving.** The programs end with `ResetSystem(EfiResetShutdown)`. Change the type to `EfiResetCold`. What happens in QEMU? What does QEMU's `-no-reboot` have to do with it? (Documentation exercise 4.)
5. **Five arguments.** Write `sum5(a, b, c, d, e)` as a function with the Microsoft convention: the first four in `ecx`, `edx`, `r8d`, `r9d` and the fifth read from the stack. Where is the fifth, from inside the callee? Call it from `efi_main` with 1, 2, 3, 4, 5 and print the result.
6. **The headers.** With `objdump -p`, `objdump -h` and `xxd`, answer for `hello.efi`: where is the `PE` signature, which number says "64-bit", where is the entry point (relative and in the file), what is the subsystem, which sections are in the file, and why would a `.bss` section have no bytes in the file?

## 28.11 Independent challenge

Write a small **command shell** as a UEFI application. It reads a line (with echo and Backspace) and understands `help`, `time` (exercise 2), `mem` (the usable memory, in MiB), `mod N` (the OSE modifier of the score N, refusing scores outside 3 to 18 as `modifier.asm` does), `off` (power off), and says `Unknown command.` to anything else. Write the test first, with `qemu_uefi.py`: it can send a whole script of lines and compare everything the shell prints. Which test is easy to get wrong? (A command that is a prefix of another; a line with trailing characters, such as `mod 3x`.)

## 28.12 Broken program

[`28-sysv-registers/`](../../debugging/broken/28-sysv-registers/): the program faults with a general-protection exception. Read the report. What do `RCX` and `RDX` hold, and what *should* they have held? The solution explains how to prove it with a second run.

## 28.13 Documentation exercise

1. In the UEFI specification (*Boot Services*, *Memory Allocation Services*), find `GetMemoryMap`. What does it return when the buffer is too small, and what does it write into `MemoryMapSize`? Check by experiment: call it with a size of 0.
2. Find the definition of `EFI_TABLE_HEADER`. How big is it, and what is the System Table's signature as a 64-bit number? Print it from a program and read it as text.
3. In the PE format documentation (Microsoft's *PE Format*, the `Subsystem` field), find the numbers for an EFI application, an EFI boot service driver and an EFI runtime driver. Link `hello.efi` with another subsystem and look at the header.
4. In QEMU's manual find what `-no-reboot` does and what the `fat:` drive form is. Why do the tests need the first, and what does the manual say about writing to the second?
5. Which console devices does OVMF have, and which one receives `-serial stdio`? (The OVMF documentation in EDK II.)

## 28.14 Summary

- **UEFI** firmware starts the PC in 64-bit mode with memory and a console set up, understands a FAT file system, and loads **program files** (`\EFI\BOOT\BOOTX64.EFI` when nothing else is configured) by name. It is not bare metal: you call its services.
- A UEFI application is a **PE32+** file, **subsystem 10**. Build it with `llvm-mc -triple=x86_64-pc-windows-msvc` and `ld -m i386pep --subsystem 10 -e efi_main`. The entry is a function: `EFI_STATUS efi_main(EFI_HANDLE, EFI_SYSTEM_TABLE *)`.
- The calling convention is **Microsoft x64**: arguments in `rcx`, `rdx`, `r8`, `r9`, then the stack **above 32 bytes of shadow space** that the caller reserves; `rdi` and `rsi` are callee-saved; `rsp` is a multiple of 16 at every `call`.
- A **protocol** is a structure of function pointers; a call is `call [rcx + offset]`, with the protocol itself as the first argument. Strings are **UCS-2** (16 bits per character) and a line ends with CR LF.
- The **System Table** leads to the console (`+64`, `+48`), the runtime services (`+88`: the clock, reset) and the boot services (`+96`: the memory map, events). `GetMemoryMap` takes five arguments and returns descriptors whose **size the firmware reports**.
- A key is read in two steps: wait for the event, then `ReadKeyStroke`; Backspace arrives as a scan code. Nothing is echoed for you.
- A program with no operating system under it is tested through its console: QEMU's serial port, `OVMF`, and a FAT disk made from a directory.
- When a program faults, the firmware prints the **exception and every register**; `RCX` and `RDX` still held our own arguments, which is how the wrong-register bug is found.

## 28.15 Transfer: other languages

UEFI is the capstone where the languages of this book meet the same ABI, and all three can build the program of §28.2. The sources are in [`reference/language-checks/`](../../../reference/language-checks/) (`ch28_hello.c`, `ch28_hello.rs`, `ch28_hello.zig`, and `ch28.mk`); `make -f ch28.mk ch28` there builds and runs them, with these tools: clang (for C), rustc 1.98 (for Rust), and Zig 0.17.1.

<!-- run: make -s -C ../../../reference/language-checks -f ch28.mk ch28 2>&1 | head -4 -->
```console
$ make -f ch28.mk ch28
######## ch28: the same UEFI hello in C, Rust and Zig, run in QEMU with OVMF
Hello from C!
Hello from Rust!
Hello from Zig!
```

- **C.** Compile with `clang --target=x86_64-pc-windows-msvc -ffreestanding -fshort-wchar` and link with the same `ld` command. The function is `UINTN __attribute__((ms_abi)) efi_main(void *image, SystemTable *st)`, and the System Table is a struct whose fields you list in the order of §28.4 (a real project uses the headers of EDK II or `gnu-efi`; I wrote only the fields needed). The compiler's code for `efi_main` is **the same machine code as `hello.asm`**:

<!-- run: make -s -C ../../../reference/language-checks -f ch28.mk ch28 2>&1 | sed -n '/^--- C:/,/^--- Rust/p' | head -n -1 -->
```console
--- C: the machine code of efi_main
sub    rsp,0x28
mov    rcx,QWORD PTR [rdx+0x40]
lea    rdx,[rip+0x0]
call   QWORD PTR [rcx+0x8]
xor    eax,eax
add    rsp,0x28
ret
```

  Chapter 25 compared the compiler's output with handwritten code; here the two agree down to the instructions: `sub rsp, 0x28` is `sub rsp, 40`.
- **Rust.** `#![no_std]`, `#![no_main]`, and `extern "efiapi" fn efi_main(...)` (`efiapi` means "the calling convention UEFI specifies", which on x86-64 is Microsoft's). This machine's Rust has no `x86_64-unknown-uefi` standard library installed (the compiler knows the target, but the library for it is not there), so the program is `no_std` and is compiled for the installed Windows target as an object, `--emit=obj`, then linked with `ld` like everything else. Its `efi_main` is again, instruction for instruction, the same seven instructions as the C and the assembly. A real Rust UEFI program would use the `uefi` crate and the `x86_64-unknown-uefi` target (`rustup target add x86_64-unknown-uefi`); I did not try the crate.
- **Zig.** `zig build-exe hello.zig -target x86_64-uefi` is a one-line build: **Zig supports UEFI as a standard target** and the standard library has `std.os.uefi` with the System Table, the protocols and the status codes as types. `main` can be `pub fn main() uefi.Error!void`. The file is 54 KB (the library's code and the PE sections for a `ReleaseSmall` build) against 4.4 KB for ours, and it prints its line in the same QEMU.
- **Python and the others.** An interpreted language has no way into this environment: a UEFI shell can run an `.efi` file, but nothing here can run a script. (MicroPython has a UEFI port; I did not test it.)

The pattern across languages: **the same ABI and the same tables**. A language that can say "this function uses the Microsoft convention" and "this struct has this layout" can write firmware, and the three here differ only in how much of the tables they have already declared for you: C nothing, Rust nothing without a crate, Zig all of it. In assembly you declare them by writing the offsets, which is why a book about assembly is a good place to understand what those declarations stand for.

**OSE milestone:** none. The chapter reimplements one OSE rule (the ability modifier) as a firmware application, and the finished program of Chapter 26 does not run here.
