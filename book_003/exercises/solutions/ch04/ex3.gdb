set pagination off
set confirm off
set debuginfod enabled off
set style enabled off
break *'bug.average'
run
printf "len=%d items=%d,%d,%d,%d\n", $rdx, ((int*)$rax)[0], ((int*)$rax)[1], ((int*)$rax)[2], ((int*)$rax)[3]
finish
printf "returned=%d\n", $rax
