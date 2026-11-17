# Appendix J — Hardware Interface Reference

How software reaches a device: I/O ports, memory-mapped registers, PCI configuration space, interrupts and DMA, with the legacy PC port map and the PCI header layout. Official sources: *Intel SDM* Volume 1 (the input/output chapter) and Volume 3 (the interrupt and exception chapter; chapter numbers differ between editions) ([intel-sdm.pdf](../../reference/manuals/vendor/intel-sdm.pdf)); the PCI Local Bus Specification (not freely redistributable and **not cached**: the header layout below is checked against a real machine instead); the QEMU device documentation for the `edu` device and `fw_cfg` (cited in Chapter 19, not cached); the datasheets of the part you drive (for the embedded chapters: [atmega328p-datasheet.pdf](../../reference/manuals/vendor/atmega328p-datasheet.pdf), the [RISC-V specification](../../reference/manuals/riscv/riscv-spec.pdf)). Teaching chapters: [Chapter 12](../chapters/12-device-interfaces/README.md) (devices as files), [Chapter 19](../chapters/19-communicating-with-hardware/README.md) (ports, MMIO, PCI, DMA under QEMU), [Chapter 20](../chapters/20-embedded-systems/README.md) (registers on microcontrollers).

<!-- diagrams: 1 -->

## J.1 Three ways to talk to a device

```text
 +------------------+--------------------------------------------------------------------+
 | port I/O         | in/out instructions, a separate 64 KiB address space (legacy PC)   |
 | MMIO             | loads/stores to physical addresses the device decodes: use         |
 |                  | volatile, and a barrier where order matters                        |
 | PCI config space | 256 bytes (4 KiB extended) per function, via ports 0xCF8/0xCFC or  |
 |                  | MMIO (ECAM): identity of the device, and where its BARs are        |
 | + interrupts     | a vector or an MSI message                                         |
 | + DMA            | the device reads/writes RAM itself: enable bus mastering first     |
 +------------------+--------------------------------------------------------------------+
```

An ordinary user process cannot do any of it directly: `ioperm`/`iopl` and `/dev/mem` are refused (the host tool `ioprobe` of Chapter 19 shows the errors); only a kernel, a boot program or a guest under QEMU can. User space reads *descriptions* of devices through `/sys` and `/proc`.

## J.2 Legacy PC port map

From the SDM and the long-standing PC convention (not re-run on hardware); the two ports in bold are exercised by `make test`: a boot sector writes to them under QEMU.

| Port(s) | Device |
|---|---|
| `0x20/0x21`, `0xA0/0xA1` | the two 8259 interrupt controllers (command / data) |
| `0x40–0x43` | 8254 timer (channel 0 drives IRQ 0; command register `0x43`) |
| `0x60`, `0x64` | keyboard controller data / status-command |
| **`0x3F8`** (`0x3F8–0x3FF`) | first 16550 serial port (COM1): data, interrupt enable, line status at +5 |
| `0xCF8`, `0xCFC` | PCI configuration address / data |
| **`0xE9`** | QEMU's debug console (a write prints the byte) |
| `0xF4` | the `isa-debug-exit` device configured by `-device isa-debug-exit,iobase=0xf4` |

Writing `OK` to COM1 from a boot sector and reading it on the host's terminal:

<!-- run: sh -c 'timeout 60 qemu-system-x86_64 -display none -device isa-debug-exit,iobase=0xf4,iosize=0x04 -no-reboot -serial stdio -monitor none -drive format=raw,file=samples/out/boot-ser.img; echo " exit=$?"' -->
```text
OK exit=1
```

## J.3 PCI configuration header (type 0), checked on this machine

```text
 offset  size  field
   0x00   2    vendor id            0x04   2   command (bit 1 memory space, bit 2 bus master)
   0x02   2    device id            0x06   2   status
   0x08   1    revision             0x09   3   class code: prog-if (0x09), subclass (0x0a), class (0x0b)
   0x0e   1    header type          0x10  24   six BARs (0x10, 0x14, ... 0x24)
```

The program reads the first bytes of every function's configuration space from `/sys/bus/pci/devices/*/config` (readable by an ordinary user) and compares vendor, device and class with `lspci -n -D`; the offsets above are the ones it decodes.

<!-- run: python3 -I samples/pcicheck.py -->
```text
devices found; fields at offsets 0, 2 and 10-11 match lspci -n -D for all of them: True
```

A BAR's low bit says what it is (0 = memory, 1 = I/O); to size one, write all ones, read back, mask the flag bits and take the two's complement. Enabling bus mastering (command bit 2) is mandatory before a device may DMA: [Chapter 19](../chapters/19-communicating-with-hardware/README.md) found that DMA silently does nothing without it.

## J.4 Rules for register code

| Rule | Why |
|---|---|
| use `volatile` pointers (`*volatile u32`) for MMIO | the compiler must not cache, merge or drop accesses |
| the empty `asm volatile ("" ::: .{ .memory = true })` is a compiler barrier; `std.atomic` gives CPU ordering; there is **no** `@fence` in 0.17.1 | [Appendix B](B-zig-systems-programming-reference.md) |
| read-modify-write a register only if the datasheet says its bits are plain read/write | write-one-to-clear and read-clear bits exist |
| after changing a device register that has an effect, read one back (or follow the datasheet's delay) | posted writes |
| never assume a width: `u8`, `u16`, `u32` accesses are different transactions | |
