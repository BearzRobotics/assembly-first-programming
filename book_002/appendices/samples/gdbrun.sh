#!/bin/sh
# gdbrun.sh SCRIPT PROGRAM: run a GDB batch script and print only what the session itself printed (no start-up chatter).
gdb -q -batch -x "$1" "$2" 2>&1 | sed -n '/^Breakpoint 1 at/,$p' | expand | grep -v '^\[Thread debugging\|^Using host libthread'
