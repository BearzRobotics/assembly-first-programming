#!/bin/bash
# strace_demo.sh ok|index - what strace shows for a normal exit and for a panic (only the calls and signals that matter).
cd "$(dirname "$0")" || exit 2
mkdir -p out
case $1 in
  ok)    strace -o out/ok.trace -e trace=writev,exit_group ./zig-out/bin/fault ok >/dev/null 2>&1; cat out/ok.trace ;;
  index) exec 2>/dev/null      # bash would report the aborted child here
         strace -f -o out/index.trace -e trace=none ./zig-out/bin/fault index >/dev/null 2>&1; tail -1 out/index.trace | sed -E 's/^[0-9]+ //' ;;
  *) echo "usage: strace_demo.sh ok|index"; exit 2 ;;
esac
