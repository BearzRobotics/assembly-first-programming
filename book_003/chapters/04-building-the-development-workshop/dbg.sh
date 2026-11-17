#!/bin/bash
# dbg.sh gdb|lldb - run a scripted debugger session on zig-out/bin/bug and print only the lines that do not depend on addresses.
cd "$(dirname "$0")"
case $1 in
  gdb)  gdb -q -batch -x session.gdb zig-out/bin/bug 2>&1 | grep -E '^(slice|returned|Value returned)' ;;
  lldb) lldb -b -o 'breakpoint set -f bug.zig -l 7' -o run -o bt zig-out/bin/bug 2>&1 | grep 'frame #' | sed -E 's/0x[0-9a-f]+ //; s/^[ *]+//' | uniq ;;
  *)    echo "usage: dbg.sh gdb|lldb"; exit 2 ;;
esac
