#!/bin/bash
# gdbb.sh SCRIPT PROGRAM [ARGS...] - run PROGRAM under GDB in batch mode: the book's settings (Chapter 2), then the commands in SCRIPT.
# Prints what GDB and the program print, without GDB's start-up messages (debuginfod, the thread library, the first stop in the dynamic
# loader after `starti`), which differ between machines.
cd "$(dirname "$0")" || exit 2
script=$1; shift
gdb -q -batch -iex 'set debuginfod enabled off' -x ../02-building-the-analysis-workbench/book2.gdbinit -x "$script" --args "$@" 2>&1 \
  | grep -v -e '^\[Thread debugging using' -e '^Using host libthread_db' -e '^\[Inferior 1 (process [0-9]*) exited' -e '^warning: Memory read failed for corefile' \
  -e '^\[Inferior 1 (process [0-9]*) killed' -e '^Program stopped\.$' -e '^0x[0-9a-f]* in _start () from /lib64/ld-linux' -e '^$'
exit "${PIPESTATUS[0]}"
