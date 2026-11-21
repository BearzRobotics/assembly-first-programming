# states.gdb - print every new value of flat's state variable (section 27.6). Run:  gdb -q -batch -x states.gdb --args out/flat TEXT
# The state variable is the 4-byte local at [rbp-4] of score() (read off the disassembly: it is the one compared with 9, 8, 7 ...).
# The second breakpoint is score's final pop rbp, just before ret (also from the disassembly): there the watchpoint is deleted, so that nothing after score is shown.
set pagination off
set debuginfod enabled off
break score
run
watch *(int *)($rbp - 4)
commands
  silent
  printf "state %d\n", *(int *)($rbp - 4)
  continue
end
break *0x401342
commands
  silent
  delete 2
  continue
end
continue
