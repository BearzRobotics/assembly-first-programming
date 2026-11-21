#!/bin/sh
# vmhandlers.sh - the disassembly of three handlers of vm1: xori (a typical one), eq (the one that can fail) and end.
for f in op_xori op_eq op_end; do
  objdump -d -M intel --no-show-raw-insn --disassemble=$f out/vm1 | sed -n '/^0000/,$p' | grep -v '^$' | grep -v '^Disassembly' | expand
done
