#!/bin/bash
# symbolize.sh [llvm|addr2line] - turn an address from a Zig stack trace into a function and a source line with llvm-symbolizer, the way you would
# for a trace from a log file. Takes the address of the frame in `at` from a real panic of the Debug build.
cd "$(dirname "$0")" || exit 2
addr=$(./zig-out/bin/fault index 2>&1 | grep ' in at ' | head -1 | sed -E 's/.*: (0x[0-9a-f]+) in at.*/\1/')
case ${1:-llvm} in
  llvm)      llvm-symbolizer --obj=zig-out/bin/fault --basenames -f "$addr" 2>/dev/null | head -2 ;;
  addr2line) addr2line -e zig-out/bin/fault "$addr" 2>&1 | head -1 ;;     # binutils' tool: see what it says
  *) echo "usage: symbolize.sh [llvm|addr2line]"; exit 2 ;;
esac
