# s8-postmortem.gdb - questions asked of the core file (no process is running).
printf "post-mortem: size=%lu nmemb=%lu\n", $rsi, $rdx
printf "data: %s", (char *)$rdi
printf "the stopped instruction is at file address %#lx\n", $pc - 0x555555554000
