#!/bin/bash
# show.sh BINARY START STOP - the instructions of a stripped (or any) binary between two addresses, Intel syntax, one per line:
# address, then the instruction. No raw bytes and no symbol decoration, so it reads like the listings of this chapter.
#   ./show.sh out/lab 0x401180 0x4011c9
objdump -d -M intel --no-show-raw-insn --start-address="$2" --stop-address="$3" "$1" | grep -E '^ +[0-9a-f]+:' | sed 's/^ *//; s/ *<[^>]*>$//; s/\t/  /g; s/  *$//'
