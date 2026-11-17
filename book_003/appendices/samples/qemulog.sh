#!/bin/sh
# Run the boot sector under QEMU with the translation log on and print the first block QEMU executed at 0x7c00:
# the bytes are the program's own first instructions (mov dx,0xe9 ; mov al,'O' ; out dx,al).
D=$(dirname "$0")
timeout 60 qemu-system-x86_64 -display none -device isa-debug-exit,iobase=0xf4,iosize=0x04 -no-reboot \
  -drive format=raw,file="$D/out/boot-dbg.img" -d in_asm -D "$D/out/q.log" >/dev/null 2>&1
grep -A2 -m1 '^0x00007c00:' "$D/out/q.log" | grep OBJD
