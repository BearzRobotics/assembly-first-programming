# gcd.gdb - print the arguments of every call of gcd_rec (the function at 0x40153c): the recursion, one line for each frame
set debuginfod enabled off
set pagination off
handle SIGUSR1 nostop noprint pass
break *0x40153c
commands
silent
printf "gcd_rec(%d, %d)\n", $edi, $esi
continue
end
run > /dev/null
