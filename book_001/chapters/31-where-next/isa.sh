#!/bin/sh
# isa.sh NAME - assemble add3.NAME.s for its target, print "NAME: N bytes: HEX" and the disassembly.
# The same four-line idea on every instruction set: assemble, extract the .text bytes, disassemble.
cd "$(dirname "$0")" || exit 2
case "$1" in
  x86_64)  T="-triple=x86_64-linux-gnu"; D="-M intel" ;;
  riscv64) T="-triple=riscv64 -mattr=+m,+a" ;;
  aarch64) T="-triple=aarch64-linux-gnu" ;;
  avr)     T="-triple=avr -mcpu=atmega328p" ;;
  arm)     T="-triple=armv7-linux-gnueabi -mcpu=cortex-a8"; D="--mcpu=cortex-a8" ;;
  mips)    T="-triple=mips-linux-gnu" ;;
  *) echo "usage: isa.sh x86_64|riscv64|aarch64|avr|arm|mips" >&2; exit 2 ;;
esac
llvm-mc -filetype=obj $T "add3.$1.s" -o "add3.$1.o" || exit 1
llvm-objcopy -O binary -j .text "add3.$1.o" "add3.$1.bin"
n=$(wc -c < "add3.$1.bin")
echo "$1: $n bytes: $(xxd -p "add3.$1.bin" | tr -d '\n')"
[ "$2" = "-d" ] && llvm-objdump -d $D "add3.$1.o" | sed -n '/<add3>:/,$p' | sed 's/^ *//' | cut -c1-70
exit 0
