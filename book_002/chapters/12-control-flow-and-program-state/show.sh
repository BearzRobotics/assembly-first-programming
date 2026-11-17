#!/bin/bash
# show.sh BINARY START STOP - the instructions of a stripped (or any) binary between two addresses, Intel syntax, one per line:
# address, then the instruction. No raw bytes, no alignment padding (nop and its relatives) and no <function+offset> decoration; a call
# keeps the name of its PLT stub (<fopen@plt>), which is a fact about the file even when it is stripped.
#   ./show.sh out/lab 0x401180 0x4011c9
objdump -d -M intel --no-show-raw-insn --start-address="$2" --stop-address="$3" "$1" | grep -E '^ +[0-9a-f]+:' | grep -vP '^ +[0-9a-f]+:\t(nop|data16|cs nop|xchg +ax,ax)' | sed 's/^ *//; s/ *<[^>]*+0x[0-9a-f]*>$//; s/\t/  /g; s/  *$//'
