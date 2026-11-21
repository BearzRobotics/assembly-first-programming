# s8-core.gdb - stop in tool_write_cb, save the process to a core file, and stop the process.
starti
source base.gdb
break *($base + 0x13350)
continue
gcore out/write_cb.core
kill
