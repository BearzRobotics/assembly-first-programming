#!/bin/sh
# dis.sh FILE FUNCTION: the instructions of one function in Intel syntax, without addresses or raw bytes
# (relocations, if any, are shown as "  reloc TYPE SYMBOL").
exec objdump -dr -M intel --no-show-raw-insn --disassemble="$2" "$1" | sed -n '/>:$/,$p' | grep -v '^$' | grep -v '^Disassembly' |
  grep -v '>:$' | sed -E 's/^\s+[0-9a-f]+:\s+(R_[A-Z0-9_]+|IMAGE_REL_[A-Z0-9_]+)\s+/  reloc \1 /; s/^ *[0-9a-f]+:\t//'
