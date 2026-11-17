# bypass.gdb - make the three checks of antidebug report "nobody is watching", from inside the debugger (section 26.5).
#   gdb -q -batch -x bypass.gdb --args out/antidebug
# The addresses are those of the three functions (found with `nm` in the unstripped build, or with Ghidra in the stripped one: the two builds have
# identical code at identical addresses). A breakpoint with `commands` that makes the function return 0 at once skips its body.
set pagination off
set debuginfod enabled off
break check_traceme
commands
  silent
  return (int)0
  continue
end
break check_tracerpid
commands
  silent
  return (int)0
  continue
end
break check_parent
commands
  silent
  return (int)0
  continue
end
run
