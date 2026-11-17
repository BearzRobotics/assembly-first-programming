# s10-record.gdb - reverse debugging: record from the entry of by_score to its ret, then walk backwards.
starti
source base.gdb
break *($base + 0x12e9)
continue
record full
tbreak *($base + 0x12f3)
continue
printf "at the ret: eax = %d\n", $eax
reverse-stepi
x/i $pc
printf "one instruction earlier: eax = %d\n", $eax
reverse-continue
x/i $pc
record stop
