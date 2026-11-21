#!/bin/bash
# show.sh BINARY FUNCTION [att|llvm]   print the disassembly of one function: Intel syntax by default, AT&T with the third
# argument att, or llvm-objdump's Intel syntax with llvm.
# Without raw bytes, tabs turned into spaces, so that the output can be quoted in the text.
syntax=intel
[ "$3" = att ] && syntax=att
if [ "$3" = llvm ]; then
  llvm-objdump -d --disassemble-symbols="$2" --x86-asm-syntax=intel --no-show-raw-insn "$1" | sed -n '5,$p' | expand | sed '${/^$/d}'
  exit
fi
objdump -d -M "$syntax" --no-show-raw-insn "$1" | awk -v f="<$2>:" '$2 == f { p = 1 } p { print } p && /^$/ { exit }' | expand | sed '${/^$/d}'
