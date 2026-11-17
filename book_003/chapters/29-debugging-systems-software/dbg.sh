#!/bin/bash
# dbg.sh gdb|lldb - scripted debugger sessions on the Debug build of `fault index`, with the output that depends on the run removed.
cd "$(dirname "$0")" || exit 2
case $1 in
  gdb)  gdb -q -batch -x sessions/index.gdb --args zig-out/bin/fault index 2>&1 | grep -E '^(\$[0-9]+ =|#[0-9]+ +0x[0-9a-f]+ in fault\.|0x[0-9a-f]+:)' | sed -E 's/0x[0-9a-f]+ in //; s/^0x[0-9a-f]+:/ADDR:/' ;;
  gdbbt) gdb -q -batch -x sessions/bt.gdb --args zig-out/bin/fault index 2>&1 | grep -E '^#[0-9]+ ' | sed -E 's/^(#[0-9]+) +0x[0-9a-f]+ in /\1 /; s/ \(.*//' ;;
  lldb) lldb --no-use-colors -b -s sessions/index.lldb zig-out/bin/fault index 2>&1 | grep -E '^ +(\* )?frame #[0-9]+: .*fault`fault\.|^error' | sed -E 's/frame #([0-9]+): 0x[0-9a-f]+ /#\1 /; s/^ +(\* )?//' ;;
  *) echo "usage: dbg.sh gdb|gdbbt|lldb"; exit 2 ;;
esac
