#!/bin/sh
# cc.sh: the sixteen condition codes: the cmovcc opcode byte and the flags each tests (flags from the Intel SDM, opcode bytes from llvm-mc).
for row in "o OF=1" "no OF=0" "b CF=1" "ae CF=0" "e ZF=1" "ne ZF=0" "be CF=1_or_ZF=1" "a CF=0_and_ZF=0" "s SF=1" "ns SF=0" "p PF=1" "np PF=0" "l SF!=OF" "ge SF=OF" "le ZF=1_or_SF!=OF" "g ZF=0_and_SF=OF"; do
  set -- $row
  b=$(echo "cmov$1 eax, edi" | llvm-mc -triple=x86_64-linux-gnu -x86-asm-syntax=intel --show-encoding 2>/dev/null | sed -n 's/.*encoding: \[0x0f,\(0x[0-9a-f]*\),.*/\1/p')
  printf "%-4s %-5s %s\n" "$1" "$b" "$(echo $2 | tr _ ' ')"
done
