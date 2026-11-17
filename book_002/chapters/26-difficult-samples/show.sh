#!/bin/sh
# show.sh start | stub - two small disassemblies of the stripped static program out/keycheck (section 26.2).
#   start: the end of _start, where the address of main is loaded.   stub: the stub at 0x401120 that the call to strcmp goes through.
D="objdump -d -M intel --no-show-raw-insn"
case $1 in
  start) e=$(readelf -h out/keycheck | awk '/Entry point/ {print $4}')
         $D --start-address=$e --stop-address=$((e + 40)) out/keycheck | grep -B1 call | expand ;;
  stub)  $D --start-address=0x401120 --stop-address=0x40112a out/keycheck | tail -n 2 | expand ;;
esac
