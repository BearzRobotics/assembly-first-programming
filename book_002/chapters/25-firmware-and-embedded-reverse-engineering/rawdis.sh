#!/bin/bash
# rawdis.sh TRIPLE FILE BASE [MATTR] - disassemble a RAW binary (no headers) with llvm-objdump as TRIPLE, pretending it is loaded at BASE.
#   rawdis.sh riscv64 out/rv_boot.bin 0x80000000 +m        rawdis.sh thumbv7m out/cm_fw.bin 0x8000000
# It wraps the bytes in a throw-away ELF object whose only section is .text at BASE, because llvm-objdump reads object files.
set -e
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
case $1 in riscv*) fmt=elf64-littleriscv;; thumb*|arm*) fmt=elf32-littlearm;; avr*) fmt=elf32-avr;; *) echo "rawdis.sh: unknown triple" >&2; exit 2;; esac
llvm-objcopy -I binary -O $fmt --rename-section .data=.text,alloc,load,code,readonly,contents "$2" "$t/x.o" 
llvm-objdump -d --triple=$1 ${4:+--mattr=$4} --adjust-vma=$3 --no-show-raw-insn "$t/x.o" | tail -n +3 | expand
