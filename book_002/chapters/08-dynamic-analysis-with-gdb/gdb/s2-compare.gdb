# s2-compare.gdb - the comparison function Chapter 7 found at file address 0x12e9: watch it work, one instruction at a time.
starti
source base.gdb
break *($base + 0x12e9)
continue
printf "by_score(%s %d, %s %d)\n", (char *)$rdi, *(int *)($rdi + 24), (char *)$rsi, *(int *)($rsi + 24)
stepi
stepi
x/i $pc
printf "eax = %d\n", $eax
stepi
x/i $pc
printf "eax = %d  (the value returned)\n", $eax
