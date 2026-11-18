#!/bin/sh
# debug.sh - run hello.elf on QEMU, stopped before its first instruction (-S) with a gdb stub on port 12345, and let LLDB drive it.
# Usage: ./debug.sh [lldb-command-file]     (default debug.lldb)
cd "$(dirname "$0")" || exit 2
timeout 60 qemu-system-riscv64 -machine virt -bios none -kernel hello.elf -nographic -serial null -monitor none -display none \
    -S -gdb tcp::12345 2>/dev/null &
sleep 1
timeout 40 lldb -b -s "${1:-debug.lldb}" 2>&1 | grep -v '^$'
wait
