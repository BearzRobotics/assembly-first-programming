#!/bin/bash
# gdbb.sh SCRIPT PROGRAM [ARGS...] - run PROGRAM under GDB in batch mode with the book's settings (Chapter 2), then the commands in SCRIPT.
cd "$(dirname "$0")" || exit 2
script=$1; shift
timeout 60 gdb -q -batch -iex 'set debuginfod enabled off' -x ../02-building-the-analysis-workbench/book2.gdbinit -x "$script" --args "$@" 2>&1 \
  | grep -v -e '^\[Thread debugging using' -e '^Using host libthread_db' -e '^\[Inferior 1 (process [0-9]*) exited' -e '^\[Inferior 1 (process [0-9]*) killed' -e '^$'
exit "${PIPESTATUS[0]}"
