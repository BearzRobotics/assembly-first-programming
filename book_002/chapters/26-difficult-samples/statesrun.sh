#!/bin/sh
# statesrun.sh INPUT... - for each INPUT, the sequence of values of flat's state variable (states.gdb), on one line.
for t in "$@"; do
  echo "input '$t':"
  gdb -q -batch -x states.gdb --args out/flat "$t" 2>&1 | grep '^state' | awk '{printf "%s ", $2} END {print ""}'
done
