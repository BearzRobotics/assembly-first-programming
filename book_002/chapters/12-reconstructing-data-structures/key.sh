#!/bin/bash
# key.sh TYPE [BINARY] - the answer key: gdb's ptype /o prints the true layout of a type from the symbol build's DWARF
# (offsets, sizes, holes and padding). Default binary: out/lab-sym.   ./key.sh 'struct item'
gdb -batch -iex "set debuginfod enabled off" -ex "ptype /o ${1}" "${2:-out/lab-sym}" 2>&1
