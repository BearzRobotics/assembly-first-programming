# ex5-writes.gdb - count the write system calls a program makes.
set $n = 0
catch syscall write
condition 1 $rax == -38
commands
  silent
  set $n = $n + 1
  continue
end
run
printf "write calls: %d\n", $n
