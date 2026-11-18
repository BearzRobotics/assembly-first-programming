# Chapter 25 — Firmware and Embedded Reverse Engineering

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 3](../03-identifying-an-executable/README.md) (identifying a file, entropy), [Chapter 4](../04-reading-disassembly/README.md) (reading disassembly), [Chapter 5](../05-working-in-ghidra/README.md) (Ghidra, headless), and from Book 1 the three machine chapters: [Chapter 28](../../../book_001/chapters/28-uefi/README.md) (firmware on a PC), [Chapter 29](../../../book_001/chapters/29-arduino/README.md) (the AVR and the Arduino Uno) and [Chapter 30](../../../book_001/chapters/30-riscv/README.md) (RISC-V under QEMU). The shared setup is [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md).

**By the end of this chapter you can:**
- Say what a firmware image is and tell a **container** (a file that holds several things) from a program.
- Identify the architecture of a raw file that has no header, and say how sure you are.
- Take an image apart: find the header and the table, the embedded file system, the compressed regions, and the region that is probably encrypted.
- Read a **memory map** from the code: find which addresses are flash, RAM and device registers, and name the device from the registers it touches.
- Load a raw file into Ghidra with the right processor, base address and entry points, and recognize the symptoms of the wrong choice.
- Run firmware without the hardware (QEMU), and say what that run proves and what it cannot.

Everything in the earlier chapters ran on the machine you sit at. Firmware does not. It is the program inside a device (a thermostat, a router, a car key) and it is delivered as a **file of bytes** with no operating system around it to tell you what it is. Nobody gives you a symbol table, a section header or even a hint of which processor it is for. This chapter is about the extra first step: *work out what you are holding*, then use the tools you already know.

## 25.1 A device, and an image of its flash

Every sample in this chapter belongs to one invented device: the **ACME sensor node**. It has three processors, as many real devices do: a RISC-V main processor that boots first, a small AVR that talks to a sensor over a serial line, and a Cortex-M3 that drives an output pin. The vendor ships its software as a single file, `device.img`, the content of the main flash chip. Nothing here is a real product, and every program was **written for this book** (the sources are in the repository, withheld from the text until a section reveals them).

```text
   flash chip on the board            what is in it (the image)
   +--------------------+             +-------------------------------+
   | 0x0000 ......      |  read out   | header + table of sections    |
   |        ......      | ==========> | boot loader  (RISC-V)         |
   |        ......      |   device.img| AVR firmware                  |
   |        ......      |             | Cortex-M3 firmware            |
   | 0x1e00 ......      |             | configuration (compressed)    |
   +--------------------+             | file system  (squashfs)       |
                                      | "secure" blob (looks random)  |
                                      +-------------------------------+
```

In practice you get such a file in one of three ways: you download the vendor's **update** (often the easiest, and often the same bytes as the flash), you read the chip through a debug port or with a clip (hardware: not covered here), or you extract it from a running system. This chapter starts from the file.

The Makefile builds everything (`make`; the toolchain versions are in its first lines: `avr-gcc` for the AVR, clang 21.1.8 and `ld.lld` for the other two, `mksquashfs` for the file system). The three programs, as separate files, are `out/avr_fw.bin`, `out/rv_boot.bin` and `out/cm_fw.bin`; `out/device.img` holds all of them. **Safe analysis, as always:** nothing here is malware or comes from a real device; the image is only ever *read*, or run in an emulator.

<!-- expect: ls out/device.img => out/device.img -->

## 25.2 What kind of file is it?

Start where Chapter 3 started: ask the tools.

<!-- run: file out/device.img out/unknown-1.bin out/unknown-2.bin out/unknown-3.bin -->
```text
$ file out/device.img out/unknown-1.bin out/unknown-2.bin out/unknown-3.bin
out/device.img:    data
out/unknown-1.bin: data
out/unknown-2.bin: data
out/unknown-3.bin: AVR firmware, reset at 0x004c
```

`file` says `data` for three of the four, and that is information: those files have **no recognized header**. (The fourth, `unknown-3.bin`, is recognized: libmagic has a rule for a table of AVR `jmp` instructions at address 0, and it even names the reset vector. Keep that in mind for the next section; it is the same observation we are about to make by hand.) An ELF file (the `.elf` files the Makefile also builds, with `file` naming their processor) names its architecture in the first bytes. A flash image does not, because the chip's reset logic, not a loader, starts it. We are on our own. There are three kinds of evidence, in the order they are cheap:

1. **The structure of the first bytes.** Most processors fetch their first instruction, or their first *vector*, from a fixed place.
2. **Statistics and signatures** (`binwalk`, entropy).
3. **Disassembling with a guess** and judging whether the result is sane code.

### The first bytes

The three unknown files, with their first 32 bytes:

<!-- run: for i in 1 2 3; do xxd -l 32 out/unknown-$i.bin; done -->
```text
$ for i in 1 2 3; do xxd -l 32 out/unknown-$i.bin; done
00000000: 0050 0020 3700 0008 8f00 0008 8f00 0008  .P. 7...........
00000010: 41f2 0551 0022 00bf 835c 0132 042a 03eb  A..Q."...\.2.*..
00000000: 3711 0001 1311 7100 ef00 4000 1301 01f9  7.....q...@.....
00000010: 2334 1106 2330 8106 233c 9104 2338 2105  #4..#0..#<..#8!.
00000000: 0c94 4c00 0c94 5600 0c94 5600 0c94 5600  ..L...V...V...V.
00000010: 0c94 5600 0c94 5600 0c94 5600 0c94 5600  ..V...V...V...V.
```

Compare them with what you know:

- **`unknown-3.bin`** repeats `0c94 xx00` every four bytes. On the AVR, `0x940c` is the first half of `jmp` (a four-byte instruction) and the second word is its target. A table of `jmp`s at address 0 is the **interrupt vector table** of an AVR (Book 1, Chapter 29): the first entry is the reset vector, and the entries that all point to the same place are interrupts nobody handles. The words are little-endian: `0c 94` is `0x940c`.
- **`unknown-1.bin`** starts with `0050 0020`, the little-endian word `0x20005000`, then `3700 0008`: `0x08000037`, then `0x0800008f` twice. The first word looks like an **address in RAM** (`0x2000_0000` is where most Cortex-M chips put their RAM, and `0x20005000` is the *end* of 20 KiB of it) and the next ones are addresses in flash (`0x0800_0000`). **Odd** addresses. That is the layout of an ARM Cortex-M **vector table**: word 0 is the initial stack pointer, word 1 the reset handler, and the low bit of a handler address is set because it is Thumb code (the processor only executes Thumb, and the bit says so).
- **`unknown-2.bin`** has no table. Its words `37 11 00 01` and `13 11 71 00` mean nothing as addresses. RISC-V instructions are 32 bits with the two low bits `11` in the standard (non-compressed) encoding: `0x37` ends in binary `…0110111`, the opcode `lui`, and the second word, `0x13`, is `…0010011`, an arithmetic-immediate. Every four-byte group that ends in the bits `11` is a strong hint.

Those are **hypotheses**. The test is to disassemble as the guessed architecture and see whether the result looks like code that someone wrote. `rawdis.sh` wraps raw bytes in a throw-away object file and gives them to `llvm-objdump`:

<!-- run: ./rawdis.sh riscv64 out/unknown-2.bin 0x80000000 +m | head -9 -->
```text
$ ./rawdis.sh riscv64 out/unknown-2.bin 0x80000000 +m | head -9
Disassembly of section .text:

0000000080000000 <_binary_out_unknown_2_bin_start>:
80000000:       lui     sp, 0x1001
80000004:       slli    sp, sp, 0x7
80000008:       jal     0x8000000c <_binary_out_unknown_2_bin_start+0xc>
8000000c:       addi    sp, sp, -0x70
80000010:       sd      ra, 0x68(sp)
```

This is sane: set up a stack pointer (`lui sp, 0x1001` then `slli sp, sp, 7` is `0x80080000`), then call a function whose first instructions allocate a frame and save registers: the **function prologue** of Chapter 4, in a different instruction set. A wrong guess gives gibberish. Try the RISC-V file as if it were AVR code and you will see how a wrong guess looks:

<!-- run: avr-objdump -D -b binary -m avr:5 out/unknown-2.bin | sed -n 7,12p | expand -->
```text
$ avr-objdump -D -b binary -m avr:5 out/unknown-2.bin | sed -n 7,12p | expand
00000000 <.data>:
   0:   37 11           cpse    r19, r7
   2:   00 01           movw    r0, r0
   4:   13 11           cpse    r17, r3
   6:   71 00           .word   0x0071  ; ????
   8:   ef 00           .word   0x00ef  ; ????
```

There is no tidy `jmp` table and the sequence of instructions is random. Equally instructive: the Cortex-M file disassembled **from byte 0** as Thumb code is gibberish too, because its first 16 bytes are *data* (the vector table), not instructions:

<!-- run: ./rawdis.sh thumbv7m out/unknown-1.bin 0x8000000 | sed -n 3,7p -->
```text
$ ./rawdis.sh thumbv7m out/unknown-1.bin 0x8000000 | sed -n 3,7p
08000000 <_binary_out_unknown_1_bin_start>:
 8000000:       str     r0, [r0, r0]
 8000002:       movs    r0, #0x0
 8000004:       movs    r7, r6
```

The `str r0, [r0, r0]` that comes out is not code. Starting from the reset vector (`0x08000037`, so the function at `0x08000036`, one byte before because of the Thumb bit) is.

> **The rule.** A disassembler never says "this is not code": it disassembles any bytes. Whether the output is *plausible* is your judgment: a prologue and an epilogue that match, calls that land on function starts, no run of instructions that make no sense together, and data that is not decoded as code.

### What `binwalk` says

`binwalk` scans a file for known signatures. With `-Y` it also tries to recognize **executable code** by disassembling with `capstone` (`-T` sets how many valid instructions in a row it needs). On the three programs one at a time:

<!-- run: for i in 1 2 3; do echo "unknown-$i.bin:"; binwalk -Y -T 20 out/unknown-$i.bin | sed -n '4,$p' | grep . ; done -->
```text
$ for i in 1 2 3; do echo "unknown-$i.bin:"; binwalk -Y -T 20 out/unknown-$i.bin | sed -n '4,$p' | grep . ; done
unknown-1.bin:
96            0x60            ARM executable code, 16-bit (Thumb), big endian, at least 20 valid instructions
unknown-2.bin:
922           0x39A           ARM executable code, 16-bit (Thumb), little endian, at least 87 valid instructions
unknown-3.bin:
177           0xB1            ARM executable code, 16-bit (Thumb), little endian, at least 32 valid instructions
```

Read this with suspicion. The guesses for `unknown-2.bin` (the RISC-V file) and `unknown-3.bin` (the AVR file) are **wrong**: the tool called both of them Thumb. The one for `unknown-1.bin` is the right architecture with the **wrong byte order** (`big endian`: our file is little-endian), and at offset `0x60`, not at the start. Not one of the three answers is fully right. The tool is guessing from instruction statistics, and a short file in a rare architecture gives it little to go on. The vector tables above told us more. Use `binwalk -Y` as one vote, never as a verdict. For the full image it is worse in a useful way:

<!-- run: binwalk -Y -T 50 out/device.img | sed -n '4,$p' | grep . -->
```text
$ binwalk -Y -T 50 out/device.img | sed -n '4,$p' | grep .
552           0x228           ARM executable code, 16-bit (Thumb), little endian, at least 96 valid instructions
```

It reports Thumb code at `0x228`. But the Thumb firmware is in the image at `0x800`; `0x228` is in the middle of the **RISC-V** boot loader (`0x100` to `0x54f`). False positives like this are normal. We will build the real picture from the structure, not from the guess.

## 25.3 Signatures, entropy, and what they cannot tell you

Run `binwalk` normally on the whole image, to look for **file-type signatures**:

<!-- run: binwalk out/device.img | sed 's/, size:.*/ [...]/' -->
```text
$ binwalk out/device.img | sed 's/, size:.*/ [...]/'
DECIMAL       HEXADECIMAL     DESCRIPTION
--------------------------------------------------------------------------------
2304          0x900           Zlib compressed data, best compression
2560          0xA00           Squashfs filesystem, little endian, version 4.0, compression:gzip [...]
```

Two finds: a **zlib** stream at `0x900` (the bytes `78 da`: the compression-method byte `78` and a flag byte that says "best compression") and a **squashfs** file system at `0xa00` (the line is shortened here; it goes on with the size, the number of inodes and the creation time; a read-only compressed file system common in routers and cameras: its first bytes are `hsqs`). Both are checked by the tool; a signature match alone is only a hint, because four bytes can appear by accident.

The next question is what the rest of the file is. Chapter 3 introduced **entropy**: the average number of bits in each byte, 0 for a constant region and 8 for bytes that look random. `entropy.py` prints it per 256-byte block:

<!-- run: python3 entropy.py out/device.img -->
```text
$ python3 entropy.py out/device.img
000000  2.61  ##########
000100  5.34  #####################
000200  5.28  #####################
000300  5.18  #####################
000400  5.34  #####################
000500  2.37  #########
000600  4.96  ####################
000700  0.76  ###
000800  4.07  ################
000900  4.61  ##################
000a00  5.90  ########################
000b00  6.98  ############################
000c00  2.20  #########
000d00  0.00
000e00  0.00
000f00  0.00
001000  0.00
001100  0.00
001200  0.00
001300  0.00
001400  0.00
001500  0.00
001600  0.00
001700  0.00
001800  0.00
001900  0.00
001a00  7.22  #############################
001b00  7.19  #############################
001c00  7.06  ############################
001d00  7.11  ############################
```

```text
   bits per byte    0     1     2     3     4     5     6     7     8
                    +-----+-----+-----+-----+-----+-----+-----+-----+
   erased flash     *                                                    all 0xff: 0.00
   text, config           ......                                         readable text: 2 to 5
   machine code                         ===========                      code: 4 to 6
   compressed                                         #########          zlib, squashfs: 6 to 8
   random / encrypted                                      ##########    near 7.2 (256-byte block)
```

Read the table. The header and table at `0x0000` are low. The blocks from `0x100` to `0x4ff` (5.2 to 5.3) are the RISC-V boot loader; `0x500` is lower (2.37) because the loader ends at `0x54f` and the rest of the block is padding; `0x600` is the AVR code. The block at `0x700` is **`0.76`**, nearly constant: the **`0xff`** padding that fills the gap after the AVR code (flash erases to all ones). `0x800` is the Cortex-M code and `0x900` the zlib stream (4.6: a short stream has not much to work with). `0xa00` and `0xb00` (5.9 and 7.0) are the compressed file system, and `0xc00` is its end and padding. The long run of **zero** from `0xd00` to `0x19ff` is the padding after the file system. And the last four blocks, `0x1a00` to `0x1dff`, are all **above 7**: that is the `secure` region.

A block of 256 random bytes cannot reach 8 (you would need every byte value to appear equally often, which 256 samples of a random source rarely do): what you see, about 7.1 to 7.2, **is** what random looks like at this block size. Two limits matter for everything you do with entropy:

- **Compressed and encrypted data look the same by entropy.** A good compressor and a good cipher both produce bytes that are close to random. The squashfs file system (compressed) and the secure region (random) cannot be told apart by the number. What *does* tell them apart is a **signature** (the `hsqs` of squashfs, the `78 da` of zlib) and a **format**: where compression has a header, a good cipher has nothing.
- **A high number is not proof of encryption.** Any region without a signature and with high entropy is *either*: you note it, you do not claim it.

So the table says: `secure` is high with no signature. We call it **"possibly encrypted or compressed with an unknown method"** and leave it there. Claiming more is a guess: say so in the report (§25.11).

## 25.4 The container format

The image has a header that no tool knows. We reconstruct it the way you would for any format (Chapter 23 is about doing this properly): look at the first bytes and form hypotheses.

<!-- run: xxd -l 64 out/device.img -->
```text
$ xxd -l 64 out/device.img
00000000: 4143 4d45 4657 3100 0100 0200 001e 0000  ACMEFW1.........
00000010: 2000 0000 0600 0000 0000 0000 2b02 0000   ...........+...
00000020: 626f 6f74 0000 0000 0001 0000 4f04 0000  boot........O...
00000030: 6176 7200 0000 0000 0006 0000 1801 0000  avr.............
```

Hypotheses from the dump:

1. The first 8 bytes are text: `ACMEFW1` and a zero. A **magic number**, and probably a version in the name.
2. Then `0100 0200`: two little-endian 16-bit numbers, 1 and 2. A **version** 1.2 is plausible (it is also what the boot loader's output will say).
3. `001e 0000` is `0x1e00` = 7680, which is the **size of the file**. Check: the file is 7680 bytes long (pinned below).
4. `2000 0000` is 32: where the **table** starts, right after this 32-byte header. `0600 0000`: **6 entries**. Then a zero word, and `2b02 0000`, 555: we guess a **checksum** (it is the sum of the 28 bytes before it; the test is to compute it).
5. At offset 32 the table: `626f 6f74 0000 0000` is `boot` in ASCII padded with zeros, then `0001 0000` (`0x100`: an **offset**) and `4f04 0000` (`0x44f` = 1103: a **length**), 16 bytes per entry.

Each hypothesis is an observation about bytes. We can test them all at once with a small parser (`sections.py`) and compare it with the numbers the boot loader will print (§25.8):

<!-- run: python3 sections.py out/device.img -->
```text
$ python3 sections.py out/device.img
magic b'ACMEFW1\x00' version 1.2 total 7680 table@32 entries 6 checksum ok
  boot    offset 0x00100 length  1103  entropy 5.82 bits/byte
  avr     offset 0x00600 length   280  entropy 5.06 bits/byte
  cm3     offset 0x00800 length   146  entropy 5.42 bits/byte
  config  offset 0x00900 length   140  entropy 6.61 bits/byte
  rootfs  offset 0x00a00 length  4096  entropy 1.46 bits/byte
  secure  offset 0x01a00 length  1024  entropy 7.81 bits/byte
```

<!-- expect: wc -c < out/device.img => 7680 -->

The parser also checks the last header field, a **checksum** (the sum of bytes 0 to 27; the header's final four bytes), and it says `ok`. Every number in the hypotheses was right. This is the typical shape: a header, a table of `(name, offset, length)` entries, the sections aligned to 256 bytes, the gaps filled with `0xff`.

```text
   offset   0         32                    128       0x100                              0x1e00
            +---------+---------------------+---------+----------------------------------------+
            | header  | table: 6 x 16 bytes | 0xff... | sections, each at a multiple of 0x100  |
            +---------+---------------------+---------+----------------------------------------+
   header:  magic(8) | major(2) minor(2) | total(4) | table offset(4) | count(4) | pad(4) | sum(4)
   entry:   name(8, NUL padded) | offset(4) | length(4)
```

Now the answer key. This is the whole program that built the image, `mkimage.py`:

<!-- listing: mkimage.py:1-9 -->
```python
#!/usr/bin/env python3
"""mkimage.py OUT - build the composite firmware image of the "ACME" node (written for this book; it is the answer key of section 25.4).

Layout (all numbers little-endian):
  header, 32 bytes:   magic "ACMEFW1\\0" (8) | major u16 (offset 8) | minor u16 (10) | total length u32 (12) | table offset u32 (16) |
                      table count u32 (20) | padding u32 (24) | header checksum u32 (28: the sum of bytes 0..27)
  table, 16 bytes per entry: name (8 bytes, NUL padded) | offset u32 | length u32
  sections, each starting at a multiple of 256, gaps filled with 0xFF (the erased state of flash)
"""
```

**A format you reconstruct is a claim; the author's code is the evidence.** Here our hypotheses and the generator agree, because we can read the generator. In your own work you cannot, and the test of a reconstructed format is that **your parser accepts every file the real tool produces and rejects the damaged ones**. The next sections check this against a second observer, the boot loader.

## 25.5 Taking the sections out

`sections.py IMAGE DIR` writes every section to its own file. For the squashfs we need a tool that reads that format (`unsquashfs`, from the same package as `mksquashfs`). `extract.sh` is a hex-friendly `dd`, and `unpack-rootfs.sh` uses it for the offset and length the table gave:

<!-- run: ./unpack-rootfs.sh -->
```text
$ ./unpack-rootfs.sh
./bin/led.sh
./etc/hostname
./etc/passwd
./etc/shadow-ish
./www/index.html
```

`binwalk -e out/device.img` does the same in one step and also unpacks the zlib stream (it writes into a directory `_device.img.extracted`; run it in an empty directory, and read its report before you open anything it made). Files from a device are **evidence about the device**: here is the one worth reading.

<!-- run: cat out/rootfs/etc/passwd; cat out/rootfs/etc/shadow-ish; cat out/rootfs/bin/led.sh -->
```text
$ cat out/rootfs/etc/passwd; cat out/rootfs/etc/shadow-ish; cat out/rootfs/bin/led.sh
root:x:0:0:root:/root:/bin/sh
operator:x:1000:1000:operator:/home/operator:/bin/sh
operator:wdY3k9:cleartext-in-a-demo
#!/bin/sh
# toggles the status LED through the AVR's serial port
echo v > /dev/ttyS1
```

`etc/passwd` names two accounts; `etc/shadow-ish` (the name is ours: not a real shadow file, because we kept the sample harmless) holds the operator's secret in plain text. Real firmware often contains this sort of find: a default account, a key, a URL of the vendor's server. We stop at the observation and write it down; what you do with a find in someone else's product is a matter for Chapter 31.

The zlib region is smaller: it is a **stream** and Python's `zlib` module reads it. The configuration it holds:

<!-- run: python3 sections.py out/device.img out/sec >/dev/null; python3 -c "import zlib; print(zlib.decompress(open('out/sec/config.bin','rb').read()).decode(), end='')" -->
```text
$ python3 sections.py out/device.img out/sec >/dev/null; python3 -c "import zlib; print(zlib.decompress(open('out/sec/config.bin','rb').read()).decode(), end='')"
# ACME node configuration (stored compressed in the image)
hostname=acme-node-07
uart0=115200,8N1
debug_uart=disabled
service_pin=4711
sample_interval_s=60
```

Two findings, and a connection: `debug_uart=disabled` is a switch (the setting is stored, so there is probably code that reads it: a hypothesis to test), and `service_pin=4711`. The AVR firmware, in the section called `avr`, has a string that contains the same number. Strings in firmware are always worth a look:

<!-- run: strings -n 6 out/sec/avr.bin -->
```text
$ strings -n 6 out/sec/avr.bin
service-code=4711
ACME-AVR v1.3 ready
```

`service-code=4711` and the banner, in the AVR program's flash. The two places agree, which is the kind of **corroboration** that turns "I saw a number" into "this device uses this number as a service code". Be careful what you claim: we have shown that the string and the setting contain the same number. We have not shown that one is read from the other.

## 25.6 Memory maps and the hardware you cannot see

A normal program's addresses mean *memory*. In firmware many addresses mean **hardware**: a store to `0x40010C0C` may light an LED. The set of what lives at which addresses is the processor's **memory map**, and recovering it is the heart of embedded reverse engineering. You recover it from three sources: the **architecture's** fixed layout (the vector table, where the reset code is), the **device manual** (the datasheet lists every register and its address), and the **code itself** (the constants that are loaded and stored through).

```text
   AVR (ATmega328P) DATA space              Cortex-M (typical)                RISC-V "virt" machine (QEMU)
   0x0000 +-----------------+               0x0800_0000 +----------+            0x0010_0000 test finisher
          | 32 registers    |                          |  flash   |            0x1000_0000 serial port
   0x0020 | I/O registers   |               0x2000_0000 +----------+            0x8000_0000 RAM (our code)
   0x0060 | extended I/O    |                          |   SRAM   |
   0x00C6 |  UDR0  <-- here |               0x4000_0000 +----------+
   0x0100 | SRAM (2 KiB)    |                          |peripherals|
   0x08FF +-----------------+               0xE000_0000 +----------+  core registers
```

On the AVR, the register addresses are in the **header the compiler used** and in the disassembly. Look at the setup in `avr_fw.bin`:

<!-- run: avr-objdump -D -b binary -m avr:5 out/avr_fw.bin | grep -n 'sts' | head -6 | expand -->
```text
$ avr-objdump -D -b binary -m avr:5 out/avr_fw.bin | grep -n 'sts' | head -6 | expand
75:  c2:        80 93 c6 00     sts     0x00C6, r24     ;  0x8000c6
80:  ce:        90 93 c5 00     sts     0x00C5, r25     ;  0x8000c5
81:  d2:        80 93 c4 00     sts     0x00C4, r24     ;  0x8000c4
83:  d8:        80 93 c1 00     sts     0x00C1, r24     ;  0x8000c1
105: 10e:       80 93 c6 00     sts     0x00C6, r24     ;  0x8000c6
```

The instruction `sts 0x00c4, r24` stores a register into data-space address `0xc4`. Which register is that? The device's header file names it, and the file is on this machine:

<!-- run: grep -n 'define UBRR0L\|define UCSR0B\|define UCSR0A\|define UDR0 ' /usr/lib/avr/include/avr/iom328p.h -->
```text
$ grep -n 'define UBRR0L\|define UCSR0B\|define UCSR0A\|define UDR0 ' /usr/lib/avr/include/avr/iom328p.h
737:#define UCSR0A _SFR_MEM8(0xC0)
747:#define UCSR0B _SFR_MEM8(0xC1)
771:#define UBRR0L _SFR_MEM8(0xC4)
787:#define UDR0 _SFR_MEM8(0xC6)
```

So `0xc4` is `UBRR0L`, the low byte of the USART's baud-rate register (`UBRR0H`, `0xc5`, is the high byte, set to zero first), `0xc1` is `UCSR0B` (enable the transmitter and the receiver), and `0xc6` is `UDR0`, the data register that transmits and receives. From the **values** loaded we can work out more. Set `UBRR0` to `0x67`, which is 103. The datasheet's formula for the normal-speed baud rate is `baud = f_osc / (16 · (UBRR + 1))`, and the Uno's crystal is 16 MHz:

<!-- expect: python3 -c "print(round(16e6 / (16 * (103 + 1))))" => 9615 -->

9615 is within 0.16% of the standard 9600 baud; so the author wanted **9600 baud**, and the chip can only get close. (The program's own source comment says the same.) This is a typical pattern: the datasheet turns a constant into a fact about the product.

The Cortex-M and the RISC-V code follow the same idea with different addresses. The Cortex-M code stores to `0x40010c00` and `0x40010c0c`, both in the 0x4000_0000 peripheral region, and reads `0x40000024`; the RISC-V boot loader writes bytes to `0x10000000` (a serial port) and a word to `0x100000`. Those constants are visible in the disassembly of the boot loader:

<!-- run: ./rawdis.sh riscv64 out/rv_boot.bin 0x80000000 +m | grep -n 'lui.*, 0x10000$\|lui.*, 0x100$' | head -4 -->
```text
$ ./rawdis.sh riscv64 out/rv_boot.bin 0x80000000 +m | grep -n 'lui.*, 0x10000$\|lui.*, 0x100$' | head -4
24:8000004c:       lui     a0, 0x10000
60:800000dc:       lui     a0, 0x10000
70:80000104:       lui     s0, 0x10000
189:800002e0:       lui     a1, 0x100
```

**But note what this does and does not give you.** The address range tells you the kind of thing (`0x4000_0000` is a peripheral on any Cortex-M). It tells you which *chip* only if you can match the offsets against a datasheet or a vendor's header file; without one, a register is a number and a guess. Our Cortex-M chip is invented, so there is no datasheet. The right thing is to name what you can prove (`GPIO output register`, from the pattern `XOR with 1 << 13` and a store to the same address) and leave the rest as `periph_40000024`.

## 25.7 Ghidra needs to be told

An ELF has a header, so Ghidra knows the processor. A raw binary has none. The headless helper of this chapter (`fw_ghidra.sh`, which runs Ghidra's `analyzeHeadless` with the options Chapter 5 only mentioned) takes the **processor**, the **load address** and, for raw files, some **entry points**, because there is no entry point in a binary without a header. First the ELF files, which name themselves:

<!-- run: for f in avr_fw rv_boot cm_fw; do ./fw_ghidra.sh out/$f.elf - - language; done -->
```text
$ for f in avr_fw rv_boot cm_fw; do ./fw_ghidra.sh out/$f.elf - - language; done
avr8:LE:24:xmega code:000000
RISCV:LE:64:default ram:80000000
ARM:LE:32:v8 08000000
```

Ghidra chose a RISC-V 64-bit processor for the boot loader, an ARM one for the Cortex-M3, and for the AVR... `avr8:LE:24:xmega`, an **XMEGA**, a different and larger AVR family than the ATmega328P. This is the first symptom of a wrong choice, and it is worth seeing what it does. The decompiled main (of the ELF, so we know where it is) starts like this:

<!-- run: ./fw_ghidra.sh out/avr_fw.elf - - decompile:FUN_code_000065 | sed -n 1,12p -->
```text
$ ./fw_ghidra.sh out/avr_fw.elf - - decompile:FUN_code_000065 | sed -n 1,12p
void FUN_code_000065(void)

{
  byte bVar1;
  char cVar2;
  undefined1 uVar3;

  DAT_mem_00c5 = 0;
  AES_INTCTRL = 0x67;
  AES_STATUS = 0x18;
  uVar3 = 0x82;
```

`AES_INTCTRL = 0x67;` is the baud-rate setup (`UBRR0L`), which Ghidra labels `AES_INTCTRL`: on an XMEGA, the data-space address `0xc4` belongs to the encryption engine. The code is correct, the labels are not. A reader who trusted the labels would write "the firmware configures the AES hardware" in the report. **Peripheral names depend on the processor definition, and a processor definition near the right chip is not the right chip.**

Now load the raw binary with a processor of our choosing. Ghidra ships no definition for the ATmega328P itself. Its list has a generic `avr8:LE:16:default` and several named ATmega variants; the closest in size is `avr8:LE:16:atmega256` (Ghidra's own description: "AVR8 for an Atmega 256", a bigger chip than ours). Loaded at address 0:

<!-- run: ./fw_ghidra.sh out/avr_fw.bin avr8:LE:16:atmega256 0 decompile:main 0x98:crt 0xca:main -->
```text
$ ./fw_ghidra.sh out/avr_fw.bin avr8:LE:16:atmega256 0 decompile:main 0x98:crt 0xca:main
void main(void)

{
  byte bVar1;
  char cVar2;

  UBRR0H = 0;
  UBRR0L = 0x67;
  UCSR0B = 0x18;
  do {
    TIMER4_COMPC();
    while( true ) {
      do {
        bVar1 = UCSR0A;
      } while ((bVar1 & 0x80) == 0);
      cVar2 = UDR0;
      if ((cVar2 == '?') || (cVar2 == 'v')) break;
      do {
        bVar1 = UCSR0A;
      } while ((bVar1 & 0x20) == 0);
      UDR0 = cVar2 + '\x01';
    }
  } while( true );
}
```

Here the labels match the datasheet for the registers (`UBRR0L`, `UCSR0B`, `UDR0`), and the code is readable: wait for a byte, if it is `?` or `v` ... In the loop Ghidra shows `TIMER4_COMPC();` where the source calls `puts_p`: the processor definition has a vector slot named `TIMER4_COMPC` at that address (the ATmega2560 has interrupt vectors that the 328P does not), so a function that happens to start there takes the name. **Another symptom of a nearly-right processor.** The skill is to see both: use the labels that match the datasheet and distrust the ones that do not. The generic definition makes the opposite trade: it has no peripheral names at all, and no wrong ones either.

<!-- run: ./fw_ghidra.sh out/avr_fw.bin avr8:LE:16:default 0 decompile:main 0x98:crt 0xca:main | sed -n 5,13p -->
```text
$ ./fw_ghidra.sh out/avr_fw.bin avr8:LE:16:default 0 decompile:main 0x98:crt 0xca:main | sed -n 5,13p
  byte bVar1;
  char cVar2;

  DAT_mem_00c5 = 0;
  DAT_mem_00c4 = 0x67;
  DAT_mem_00c1 = 0x18;
  do {
    FUN_code_0058();
    while( true ) {
```

How did we know where to start? The options after the language and base are entry points, one `ADDRESS:NAME` each. On an AVR the reset vector at 0 is `jmp 0x98` (the C start-up code), which ends in `call 0xca; jmp ...`: the `call` is `main`, and the `jmp` after it is `exit`. Ghidra's analysis does not find them in a headerless file, so we told it. The Cortex-M and RISC-V cases:

<!-- run: ./fw_ghidra.sh out/cm_fw.bin ARM:LE:32:Cortex 0x08000000 functions 0x08000010:key_ok 0x08000036:reset_handler -->
```text
$ ./fw_ghidra.sh out/cm_fw.bin ARM:LE:32:Cortex 0x08000000 functions 0x08000010:key_ok 0x08000036:reset_handler
08000010    38 key_ok
08000036    88 reset_handler
```

The second address, `0x08000036`, is the **reset vector minus one** (the table said `0x08000037`; the odd bit is the Thumb flag, not part of the address). And `key_ok` was found by reading the disassembly of the ELF, where the function has a name; in a real image you would look for the function the reset handler calls. In the raw RISC-V case the load address is where the boot loader runs (`0x80000000`: the address QEMU's `virt` machine starts at, which we know because Book 1, Chapter 30 explains it):

<!-- run: ./fw_ghidra.sh out/rv_boot.bin RISCV:LE:64:default 0x80000000 functions 0x80000000:_start -->
```text
$ ./fw_ghidra.sh out/rv_boot.bin RISCV:LE:64:default 0x80000000 functions 0x80000000:_start
ram:80000000    12 _start
ram:8000000c   856 FUN_ram_8000000c
ram:80000364   116 FUN_ram_80000364
```

The three decisions (processor, base, entry points) each have a **symptom when wrong**:

| Wrong decision | What you see |
|---|---|
| processor of the wrong family | garbage instructions, no plausible prologues, decompiler fails |
| processor of the right family, wrong variant | readable code with wrong peripheral names (our AVR case) |
| base address wrong | calls and jumps land in the middle of nothing; strings are not found (their addresses are absolute) |
| no entry points | nothing, or one function: Ghidra has no starting point to follow |

## 25.8 Running it without the hardware

Two of our three programs can run in an emulator, and the chapter's test does it.

**The AVR**, in QEMU's Arduino Uno machine (Book 1, Chapter 29 uses it; it is the same helper), and a small script that sends bytes and prints the replies:

<!-- run: python3 avr_session.py out/avr_fw.bin v '?' a -->
```text
$ python3 avr_session.py out/avr_fw.bin v '?' a
start-up: b'ACME-AVR v1.3 ready\r\n'
sent 'v': b'1.3\r\n'
sent '?': b'service-code=4711\r\n'
sent 'a': b'b'
```

The firmware says its banner, answers `v` with its version and `?` with the service code: what we found with `strings`, now observed. It sends back `b` for `a` (the last branch: add one to every other byte). The strings we found were **reachable**; running it shows the command that reaches them, which `strings` could not. (Remember the QEMU Uno model's limits: it has the serial port and timers; no sensor, no pins that you can touch, and timing is wall-clock.)

**The boot loader and the image**, in QEMU's RISC-V `virt` machine, with the image loaded at the address the loader expects. The loader parses the header, checks the checksum and prints what it found:

<!-- run: make -s boot -->
```text
$ make -s boot
ACME-RV boot loader
image version 1.2
  boot offset 0x0100 length 1103
  avr offset 0x0600 length 280
  cm3 offset 0x0800 length 146
  config offset 0x0900 length 140
  rootfs offset 0x0a00 length 4096
  secure offset 0x1a00 length 1024
boot ok
```

This is a **second, independent observer** of the format. It reads the same offsets and lengths that `sections.py` printed, from the code and not from our reading of the bytes, and the two agree. It also checks the checksum: a boot loader that finds `bad header checksum` stops. If you change one bit of the header, you can watch it happen (Exercise 6).

The loader is the program in `samples/rv_boot.c`. With it we can finally close the loop on the whole chapter. The sources (the answer key):

<!-- listing: samples/rv_boot.c:16-38 -->
```c
void boot_main(void) {
    puts_("ACME-RV boot loader\n");
    if (!same(IMAGE, "ACMEFW1", 8)) { puts_("no image\n"); *FINISH = 0x3333; for (;;) ; }
    unsigned sum = 0;
    for (int i = 0; i < 28; i++) sum += IMAGE[i];
    if (sum != rd32(IMAGE + 28)) { puts_("bad header checksum\n"); *FINISH = 0x3333; for (;;) ; }
    puts_("image version "); putdec(rd16(IMAGE + 8)); putc_('.'); putdec(rd16(IMAGE + 10)); putc_('\n');
    unsigned table = rd32(IMAGE + 16), count = rd32(IMAGE + 20);
    for (unsigned i = 0; i < count; i++) {
        const unsigned char *e = IMAGE + table + 16 * i;
        puts_("  "); for (int k = 0; k < 8 && e[k]; k++) putc_(e[k]);
        puts_(" offset "); puthex(rd32(e + 8)); puts_(" length "); putdec(rd32(e + 12)); putc_('\n');
    }
    puts_("boot ok\n");
    *FINISH = 0x5555;
    for (;;) ;
}

__attribute__((naked, section(".text.start"))) void _start(void) {
    __asm__ volatile("li sp, 0x80080000\n call boot_main");
}
```

**The Cortex-M3 firmware cannot be run here**: no ARM emulator is installed on the machine that wrote this book (`qemu-system-arm` would run it, with a made-up chip's addresses unmapped). Everything we say about it comes from reading (the vector table, the disassembly, Ghidra). It is a good thing to have in a chapter about **the limits of software-only investigation**: the next section is about them.

## 25.9 What software-only investigation cannot tell you

Having no hardware costs you specific things:

- **Real peripheral behavior.** QEMU's AVR serial port answers instantly; the real chip is slower, has a FIFO, a baud-rate error and noise. Code can pass in the emulator and fail on the board.
- **Timing.** Hardware timers, interrupts that arrive at a fixed rate, a watchdog that resets the device: an emulator can model some of them (Book 1, Chapter 29 shows the AVR's timers run, loosely) and none exactly.
- **What happens at boot.** A boot ROM in the chip, lock bits, a secure boot that checks a signature: none of this is in the flash image, and none of it can be read from it. A real device may refuse to run a modified image that an emulator would happily run.
- **Hardware that is not in the file.** Pin multiplexing, an external chip the code talks to, a sensor on the other end of a serial line: the code is half of the interface.
- **Encrypted regions.** `secure` has no signature and no clue. The key may be in a chip's fuses, not in the flash. Entropy tells you it is there; it cannot tell you what it is.

So firmware conclusions are labelled: **confirmed in emulation**, **read from the code, not run**, **inferred from the datasheet**, **guess**. The investigation report of §25.11 has a column for it.

## 25.10 Guided exercises

The image and the three programs are built by `make`. For each exercise, write your finding in a few lines with the commands that show it, then compare with [the solutions](../../exercises/solutions/README.md).

1. **Three nameless files.** Decide the architecture of `out/unknown-1.bin`, `unknown-2.bin` and `unknown-3.bin` from the first bytes and one disassembly each. State, for each, the evidence that decided it.
2. **The file system.** Extract the squashfs from `out/device.img` and find the file that contains a secret. Which account does it belong to?
3. **The configuration.** Decode the zlib region. Which setting controls a debug interface, what is its value, and where else in the image does the service number appear?
4. **The baud rate.** From `out/avr_fw.bin` alone (no source), what are the baud rate and the clock frequency assumed? Which three registers does the code write before it prints the banner?
5. **The key check.** The function `key_ok` of the Cortex-M firmware compares a hash of four bytes with a constant. Read it (disassemble the ELF) and find the four **capital letters** that make it return 1.
6. **The checksum.** Make a copy of the image, flip one bit in the first 28 bytes, and boot it (`qemu-system-riscv64`, as in the `boot` target of the Makefile). What does the loader say? Then fix the checksum by hand and boot it again.

## 25.11 Independent challenge: the image of a second vendor

`out/device2.img` is a firmware image from a **different vendor** (the Makefile builds it). Nothing about its layout is documented. The answer key is `answer-key/mkimage2.py` (do not read it first). Find and document:

1. The container's **magic number**, the **byte order** of its numbers, and the layout of its header and table.
2. The kind of each section, and the architecture of the code section.
3. A **maintenance password** that is stored in the image. (It is not in plain sight.)

Write your **investigation report** with this table for the claims, filled for each finding:

| Claim | Evidence (command and observation) | Status |
|---|---|---|
| (what you say is true) | (the bytes or the output that show it) | **confirmed** (observed directly) / **inferred** (from a pattern) / **guess** |

Then compare with the answer key. The lesson is in the differences.

## 25.12 Documentation exercise

1. In the ATmega328P datasheet (Microchip's ATmega328P datasheet, the chapter on "USART0"), find the address of the **USART data register** and the formula for the baud-rate register. Check both: the address in `/usr/lib/avr/include/avr/iom328p.h` and in the instruction that sends a byte in `out/avr_fw.bin`; the formula against the numbers in the firmware.
2. In `man 1 binwalk` (or `binwalk --help`) find what `-E` does and why plotting needs more packages than the scan. Run `entropy.py` instead and say what you give up.
3. In the QEMU documentation (`qemu-system-riscv64 -machine virt,help`; and the "RISC-V System emulator" manual page), find the address of the serial port of the `virt` machine and confirm that the boot loader uses it.

## 25.13 Summary

- A firmware image is a container: header, table, sections. You work out the format from the bytes, then check it against a second observer (here, the boot loader).
- The architecture of a raw file is found from its structure (vector tables, instruction encodings) and **tested** by disassembling and judging the result. `binwalk -Y` is a vote, not an answer: it was wrong twice here.
- Entropy separates code, text and padding from compressed or encrypted data; it **cannot** separate compressed from encrypted. A signature or a format can.
- A memory map turns addresses into hardware: the architecture fixes some, the datasheet names the rest, and constants in the code (`UBRR0 = 103` is 9600 baud at 16 MHz) become facts.
- Ghidra needs the processor, the base address and entry points. The wrong variant of the right processor produces readable code with wrong peripheral names: check labels against the datasheet.
- An emulator proves that code runs and what it says; it does not prove timing, hardware behavior, or what the real boot chain would accept.

**Carry forward.** Chapter 26 turns to programs that fight the analyst: packed, obfuscated, self-modifying. The recipe is the same: observe, hypothesize, test, label what is confirmed. Chapter 24 (network protocols) and Chapter 23 (file formats) go deeper on reconstructing formats and protocols, which this chapter used on a small scale.
