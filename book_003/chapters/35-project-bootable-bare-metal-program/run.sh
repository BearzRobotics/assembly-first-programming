#!/bin/sh
# run.sh KERNEL [MEM] - run a Multiboot kernel under QEMU the way the acceptance test does: TCG, `pc` machine, qemu64 CPU,
# serial port on standard output, the isa-debug-exit device, no display, no reboot.  QEMU's exit status is (code << 1) | 1.
exec qemu-system-x86_64 -accel tcg -machine pc -cpu qemu64 -m "${2:-64}" -nodefaults -display none -no-reboot \
  -device isa-debug-exit,iobase=0xf4,iosize=0x04 -kernel "$1" -serial stdio
