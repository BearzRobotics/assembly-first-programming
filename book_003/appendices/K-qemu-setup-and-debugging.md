# Appendix K — QEMU Setup and Debugging

QEMU is this book's test bench for everything that needs a machine: bootloaders, kernels, firmware, device drivers. This appendix is the command-line cookbook and the debugging recipes; the shared setup of the emulators is in [Appendix A](../../book_001/appendices/A-linux-wsl-setup.md). Official source: the QEMU documentation (`qemu-system-x86_64 -help`, the manual at qemu.org; version differences matter: the machine used for the tests has **QEMU 10.2.1**, and the online pages describe a newer one). Everything below was run by `make test` with `-display none` (no window: tests must work over SSH and in CI). Teaching chapters: [Chapter 4](../chapters/04-building-the-development-workshop/README.md) (the workshop), [Chapter 16](../chapters/16-understanding-the-boot-process/README.md) and [Chapter 17](../chapters/17-building-a-bootloader/README.md) (x86 boot), [Chapter 19](../chapters/19-communicating-with-hardware/README.md), [Chapter 20](../chapters/20-embedded-systems/README.md) (RISC-V and AVR); Book 1's [Appendix A](../../book_001/appendices/A-linux-wsl-setup.md) covers installing the emulators.

<!-- diagrams: 1 -->

## K.1 The shape of a test run

```text
 build a bootable thing
        |
        v
 +--------------------------------------------------------------------------------------+
 | timeout 60  qemu-system-ARCH  -display none  [machine and devices]  [output route]   |
 +--------------------------------------------------------------------------------------+
   output: -debugcon stdio (port 0xe9)   -serial stdio (COM1)   semihosting on ARM/RISC-V
   exit  : -device isa-debug-exit,iobase=0xf4,iosize=0x04      status = (code << 1) | 1
   guard : timeout 60 qemu-...                                  a hung guest must not hang the test
        |
        v
 diff the captured output with the expected text; check the exit status
```

## K.2 The options that matter

| Option | Use |
|---|---|
| `-display none` | no window; `-nographic` also redirects the serial port to the terminal |
| `-drive format=raw,file=IMG` | boot from a raw disk image; `-kernel FILE` loads a Linux/multiboot kernel directly; `-bios FILE`, `-pflash` for firmware (OVMF for UEFI) |
| `-serial stdio -monitor none` | guest COM1 on standard input/output |
| `-debugcon stdio` | guest port `0xe9` on standard output |
| `-device isa-debug-exit,iobase=0xf4,iosize=0x04` | guest exits QEMU by writing to port `0xf4` |
| `-no-reboot` | exit instead of rebooting after a triple fault (turns crashes into test failures) |
| `-machine virt` (RISC-V, ARM) / `-machine pc`, `q35` (x86) | the board |
| `-accel tcg` | pure emulation (the book's tests: deterministic, no KVM needed; KVM changes some firmware-reported values) |
| `-S -gdb tcp:127.0.0.1:PORT` (`-s` = port 1234) | freeze at reset and open the gdb stub |
| `-d in_asm,int,cpu_reset -D FILE` | log translated code, interrupts and exceptions, resets |

Devices used by the book are present in this build: `edu` (a teaching DMA device), `pci-testdev` and `isa-debug-exit`:

<!-- run: sh -c 'qemu-system-x86_64 -device help 2>&1 | grep -oE "name \"(edu|isa-debug-exit|pci-testdev)\"" | sort' -->
```text
name "edu"
name "isa-debug-exit"
name "pci-testdev"
```

and the RISC-V board of Chapter 20:

<!-- run: sh -c 'qemu-system-riscv64 -machine help | grep -E "^virt " | cut -c1-40' -->
```text
virt                 RISC-V VirtIO board
```

## K.3 A complete run: output and exit status

The boot sector of [Appendix I](I-bios-and-uefi-reference.md), run with the debug console and the exit device (status 1 means the guest wrote 0):

<!-- run: sh -c 'timeout 60 qemu-system-x86_64 -display none -debugcon stdio -device isa-debug-exit,iobase=0xf4,iosize=0x04 -drive format=raw,file=samples/out/boot-dbg.img -no-reboot; echo " exit=$?"' -->
```text
OK exit=1
```

## K.4 Debugging a guest

**gdb stub.** Start QEMU frozen, connect, inspect. In real mode at reset `CS` is `0xf000` and `RIP` is `0xfff0`:

<!-- run: samples/qemugdb.sh -->
```text
cs=0xf000 rip=0xfff0
```

Notes learned the hard way (they are in the chapters, collected here): do **not** `set architecture i8086` (the stub's register packet is 64-bit: gdb then misreads it); gdb cannot unwind through a naked interrupt stub (use `bt 2` and read memory); Zig's globals are minimal symbols (use addresses from `nm`); and QEMU start-up can be slow on a loaded machine, so give tests generous timeouts and unique ports (this appendix's test uses port 19801).

**The translation log.** `-d in_asm` records each block QEMU runs, so you can prove *what executed and where*: the first block at `0x7c00` is the boot sector's own first instructions (`mov dx, 0xe9 ; mov al, 'O' ; out dx, al`):

<!-- run: samples/qemulog.sh -->
```text
OBJD-T: bae900b04fee
```

For interrupts and exceptions use `-d int` (it logs every delivery with the vector and error code): the tool the diagnosis in [Chapter 18](../chapters/18-interrupts-and-exceptions/README.md) uses to find a broken interrupt stub. The monitor (`-monitor stdio`) offers `info registers`, `info pci`, `x/` and `xp/`: [Chapter 19](../chapters/19-communicating-with-hardware/README.md) compares its `info pci` with the guest's own scan.

## K.5 Other architectures

RISC-V (`qemu-system-riscv64 -machine virt -bios none -kernel ELF`, output on the 16550 at `0x10000000`, exit through the test finisher at `0x100000`: addresses of QEMU's `virt` board, not re-run here) is used in [Chapter 20](../chapters/20-embedded-systems/README.md); AVR is run under `simavr`, not QEMU, by Book 1's [Chapter 29](../../book_001/chapters/29-arduino/README.md). `qemu-system-arm` and `qemu-system-riscv32` were **not** installed on the machine that tested these chapters, so the Cortex-M3 and riscv32 builds of Chapter 20 are built and inspected but never run; `sudo apt install qemu-system-arm` adds the first.
