#!/bin/sh
# Disassemble the two waiting loops of src/voldemo.zig (32-bit x86, ReleaseSmall), without addresses or encodings.
cd "$(dirname "$0")" || exit 1
for f in wait_plain wait_volatile; do
  echo "$f:"
  llvm-objdump -d --no-show-raw-insn --no-addresses --disassemble-symbols=$f out/voldemo.o | sed -n '/^<'$f'>:/,$p' | sed 1d | sed '/^$/d;s/^[[:space:]]*/    /'
done
