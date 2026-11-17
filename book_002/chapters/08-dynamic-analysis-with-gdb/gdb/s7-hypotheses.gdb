# s7-hypotheses.gdb - three breakpoints for three of Chapter 7's hypotheses: H1 main (0x0dda0), H4 operate (0x22550), H2 the version printer (0x1e5b0).
starti
source base.gdb
break *($base + 0xdda0)
break *($base + 0x22550)
break *($base + 0x1e5b0)
commands 1-3
  silent
  continue
end
continue
info breakpoints
