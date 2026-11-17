# s5-callback.gdb - every call of tool_write_cb (file address 0x13350): its arguments are (ptr, size, nmemb, userdata).
starti
source base.gdb
break *($base + 0x13350)
commands
  silent
  printf "tool_write_cb: size=%lu nmemb=%lu, %lu bytes\n", $rsi, $rdx, $rsi * $rdx
  continue
end
continue
