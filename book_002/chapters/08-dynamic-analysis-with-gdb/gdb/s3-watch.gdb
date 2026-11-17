# s3-watch.gdb - who changes the balance? The global is at 0x404018 (balance-stripped is not position independent).
starti
watch *(int *)0x404018
commands
  silent
  printf "balance is now %d (the instruction before %#lx changed it)\n", *(int *)0x404018, $pc
  continue
end
continue
