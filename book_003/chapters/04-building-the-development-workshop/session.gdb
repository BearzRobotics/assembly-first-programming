set pagination off
set confirm off
set debuginfod enabled off
set style enabled off
break *'bug.average'
run
printf "slice length (rdx) = %d\n", $rdx
printf "slice items (rax)  = %d %d %d %d\n", ((int*)$rax)[0], ((int*)$rax)[1], ((int*)$rax)[2], ((int*)$rax)[3]
finish
printf "returned (rax)     = %d\n", $rax
