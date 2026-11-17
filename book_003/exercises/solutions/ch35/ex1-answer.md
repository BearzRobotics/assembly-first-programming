# Exercise 1: the exceptions in QEMU's own log

Command (from the chapter directory; `-d int` makes QEMU log every exception and interrupt, `-D` names the log file):

    qemu-system-x86_64 -accel tcg -machine pc -cpu qemu64 -m 64 -nodefaults -display none -no-reboot \
        -device isa-debug-exit,iobase=0xf4,iosize=0x04 -kernel zig-out/bin/bm.elf -serial null -d int -D LOG
    grep -E '^ *[0-9]+: v=' LOG

QEMU logs exactly two exceptions, in this order:

    0: v=00 e=0000 ... IP=0008:0000000000100804  divide error, no error code, in our code segment (selector 0x08)
    1: v=0e e=0002 ... CR2=0000000000800000  page fault, error code 2, the address in CR2

The `eip` the kernel printed for the divide error (`0x00100804`) is the `IP` QEMU logged: the fault pushes the address of the
instruction that faulted, not of the next one (this is why the handler has to step over the `div`).  Error code 2 is binary 010:
bit 0 (P) clear, so the page was not present; bit 1 (W/R) set, so the access was a write; bit 2 (U/S) clear, so supervisor mode.

```values
vector_1 = 00
error_1 = 0000
ip_1 = 0008:00100804
vector_2 = 0e
error_2 = 0002
cr2_2 = 0000000000800000
```
