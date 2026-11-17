#!/bin/sh
# debug.sh - run fw-rv64.elf on QEMU, stopped before its first instruction (-S) with a gdb stub on port 19701, and let LLDB drive it.
# Usage: ./debug.sh [lldb-command-file]     (default debug.lldb)
cd "$(dirname "$0")" || exit 2
timeout 60 qemu-system-riscv64 -machine virt -bios none -kernel zig-out/bin/fw-rv64.elf -nographic -serial null -monitor none -display none \
    -S -gdb tcp::19701 2>/dev/null &
sleep 1
# lldb cannot evaluate Zig expressions, so the address of fw_rv.counter comes from the symbol table
counter=$(llvm-nm zig-out/bin/fw-rv64.elf | awk '/ fw_rv.counter$/ {print $1}' | sed 's/^0*//')
sed "s/@COUNTER@/$counter/" "${1:-debug.lldb}" > .debug.lldb.tmp
timeout 40 lldb -b -s .debug.lldb.tmp 2>&1 | grep -E '^---|^ +(pc|sp|a0) =|^0x[0-9a-f]+: ' | sed 's/ fw-rv64.elf`.*//'
rm -f .debug.lldb.tmp
wait
