# ex3-bytes.gdb - print the 8 bytes of every AF_INET sockaddr passed to connect().
catch syscall connect
condition 1 $rax == -38
commands
  silent
  if *(unsigned short *)$rsi == 2
    x/8xb $rsi
  end
  continue
end
run
