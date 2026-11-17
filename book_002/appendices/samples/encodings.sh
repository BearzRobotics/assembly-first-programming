#!/bin/sh
# encodings.sh FILE: assemble each line of FILE (Intel syntax) with llvm-mc and print "instruction  ->  bytes".
llvm-mc -triple=x86_64-linux-gnu -x86-asm-syntax=intel -output-asm-variant=1 --show-encoding "$1" | grep 'encoding:' |
  sed -E 's/^\s+//; s/\t+/ /g; s/\s+# encoding: \[(.*)\]$/  ->  \1/' | awk -F'  ->  ' '{gsub(/0x/,"",$2); gsub(/,/," ",$2); printf "%-40s %s\n", $1, $2}'
