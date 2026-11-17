# s1-main.gdb - where was the program loaded, and what does main receive? (tally-stripped; Chapter 7 found main at file address 0x12f4)
starti
source base.gdb
printf "the program's file is loaded at %#lx\n", $base
printf "main (file address 0x12f4) is at %#lx in the process\n", $base + 0x12f4
break *($base + 0x12f4)
continue
printf "argc = %d\n", $edi
printf "argv[1] = %s\n", *(char **)($rsi + 8)
printf "argv[2] = %s\n", *(char **)($rsi + 16)
x/3i $pc
