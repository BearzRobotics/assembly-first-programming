#!/bin/sh
# Exercise 6: in the control firmware (fw-rv64-nobss), stop at main() and read the first word of fw_rv.table.
# The address comes from the symbol table; QEMU's gdb stub is on port 19702.
cd "$(dirname "$0")/../../../chapters/20-embedded-systems" || exit 2
timeout 60 qemu-system-riscv64 -machine virt -bios none -kernel zig-out/bin/fw-rv64-nobss.elf -nographic -serial null -monitor none -display none \
    -S -gdb tcp::19702 2>/dev/null &
sleep 1
table=$(llvm-nm zig-out/bin/fw-rv64-nobss.elf | awk '/ fw_rv.table$/ {print $1}' | sed 's/^0*//')
cat > .ex6.lldb.tmp <<EOF
target create zig-out/bin/fw-rv64-nobss.elf
gdb-remote 19702
breakpoint set -n fw_rv.main
continue
memory read --format hex --size 4 --count 2 0x$table
kill
EOF
timeout 40 lldb -b -s .ex6.lldb.tmp 2>&1 | grep -E '^0x[0-9a-f]+: '
rm -f .ex6.lldb.tmp
wait
