# Exercise 2: the first instruction under gdb

QEMU is started frozen (`-S`) with its gdb stub on 127.0.0.1:18651.  The stub of `qemu-system-x86_64` always speaks the 64-bit
register layout, which a 32-bit ELF file in gdb rejects ("Remote 'g' packet reply is too long"); `qemu-system-i386` (the same `pc`
machine) speaks the 32-bit layout, so this exercise uses it.  Then:

    gdb -batch -nx -ex 'file zig-out/bin/bm.elf' -ex 'target remote 127.0.0.1:18651' -ex 'hbreak _start' -ex continue \
        -ex 'info registers eax ebx eip' -ex 'x/wx $ebx'

At the first instruction of `_start` (`hbreak`, a hardware breakpoint, is the safe habit this early: nothing of the guest has run):

* `eax` = `0x2badb002`, the Multiboot magic: the loader says "I am a Multiboot loader".
* `ebx` = the physical address of the boot-information structure (QEMU put it at `0x9500`; another QEMU may choose another
  address, so only "below 1 MiB and not zero" is checked).
* the first word at `ebx` is the `flags` field; its bit 6 is set (`0x24f` = binary 10 0100 1111), which is the loader saying
  "the memory map is valid".
* `eip` = the address of `_start` (`0x10000c`).

```values
magic = 0x2badb002
ebx_below_1mib = yes
flags_bit6 = set
eip_is_start = yes
```
