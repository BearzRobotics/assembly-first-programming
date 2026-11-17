# s4-connect.gdb - every connect() curl makes, decoded. catch syscall stops twice per call (entry and return); at the
# entry the kernel's convention has put -ENOSYS (-38) in rax, which is how the condition picks the entries.
catch syscall connect
condition 1 $rax == -38
commands
  silent
  set $fam = *(unsigned short *)$rsi
  if $fam == 2
    set $port = (*(unsigned char *)($rsi+2) << 8) | *(unsigned char *)($rsi+3)
    set $ip = (unsigned char *)($rsi+4)
    printf "connect: family=%d (AF_INET) port=%d address=%d.%d.%d.%d\n", $fam, $port, $ip[0], $ip[1], $ip[2], $ip[3]
  else
    printf "connect: family=%d (not AF_INET): %s\n", $fam, (char *)($rsi + 2)
  end
  continue
end
run
