#!/bin/bash
# show.sh BINARY FUNCTION   the instructions of one function in Intel syntax, without addresses or bytes (a jump target stays an address)
llvm-objdump -d -M intel --no-show-raw-insn --disassemble-symbols="$2" "$1" | sed -n '/>:$/,$p' | sed 1d | sed 's/^ *[0-9a-f]*:[[:space:]]*//' | sed '/^$/q' | grep -v '^$\|^nop'
