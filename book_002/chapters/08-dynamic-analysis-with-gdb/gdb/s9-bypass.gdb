# s9-bypass.gdb - defeat the ptrace check. catch syscall stops at the entry and again at the return; at the return rax holds the
# result (-1: "already traced"), and we replace it with 0 ("not traced") before the program looks at it.
catch syscall ptrace
run
printf "stopped at the entry of ptrace(request=%ld)\n", $rdi
continue
printf "stopped at the return of ptrace: rax = %ld\n", $rax
set $rax = 0
continue
