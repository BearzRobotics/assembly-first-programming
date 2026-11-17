#!/bin/sh
# dis.sh FILE FUNCTION - one function of an object file, Intel syntax, without addresses (the same layout as Book 2's show.sh)
objdump -d -M intel --no-show-raw-insn "$1" | awk -v f="<$2>:" '$2 == f {p = 1; next} p && /^$/ {exit} p {sub(/^ *[0-9a-f]+:\t?/, ""); print}'
