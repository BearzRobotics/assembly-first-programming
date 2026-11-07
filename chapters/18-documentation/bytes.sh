#!/bin/sh
# bytes.sh - what bytes is this instruction, and what instruction are these bytes?   (an experiment in one line)
#
#   ./bytes.sh 'add rax, rbx' 'mov eax, 1'      assemble: show each instruction with its machine-code bytes
#   ./bytes.sh --dis 48 01 d8                   disassemble: show the instruction for hexadecimal bytes
#
# Uses llvm-mc, so it answers for THIS assembler (Intel syntax, 64-bit). The manual says what an instruction should
# do; this tells you what the tool you actually have makes of it.
case "$1" in
  --dis)
    shift
    for b in "$@"; do printf '0x%s ' "${b#0x}"; done | llvm-mc --disassemble -triple=x86_64 --output-asm-variant=1 2>&1 | sed '/^\t\.text$/d' | tr '\t' ' ' | sed 's/^ *//'
    ;;
  "")
    echo "usage: bytes.sh 'instruction' ...     or     bytes.sh --dis HEXBYTE ..." >&2; exit 2
    ;;
  *)
    for insn in "$@"; do
      printf '.intel_syntax noprefix\n%s\n' "$insn" | llvm-mc -triple=x86_64 --show-encoding --output-asm-variant=1 2>&1 |
        sed -n 's/^[[:space:]]*\(.*[^ ]\)[[:space:]]*# encoding: \[\(.*\)\]$/\1@@\2/p; /error/p' |
        awk -F'@@' 'NF == 2 { gsub(/\t/, " ", $1); gsub(/0x/, "", $2); gsub(/,/, " ", $2); printf "%-22s -> %s\n", $1, $2; next } { print }'
    done
    ;;
esac
