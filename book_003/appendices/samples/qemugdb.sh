#!/bin/sh
# Start QEMU frozen at the reset vector with its gdb stub on 127.0.0.1:19801, ask gdb for the registers, then kill QEMU.
D=$(cd "$(dirname "$0")" && pwd)
python3 -I "$D/mkboot.py" "$D/out/boot-dbg.img"
qemu-system-x86_64 -display none -S -gdb tcp:127.0.0.1:19801 -drive format=raw,file="$D/out/boot-dbg.img" >/dev/null 2>&1 &
pid=$!; trap 'kill $pid 2>/dev/null' EXIT
sleep 1
gdb -q -batch -ex 'set pagination off' -ex 'target remote 127.0.0.1:19801' -ex 'printf "cs=%#x rip=%#x\n", $cs, $rip' 2>&1 | grep '^cs='
