# challenge-guard2.gdb - defeat both checks of guard2. Run from chapters/08-dynamic-analysis-with-gdb through gdbb.sh (it needs lab/clean-status).
# Check 1 reads /proc/self/status for a non-zero TracerPid: we redirect its openat() to a file of ours whose TracerPid is 0. The path string lives in
# the program's read-only data, but ptrace may write to it, and the new path (17 bytes with its NUL) is no longer than the old one (18).
# Check 2 is ptrace(PTRACE_TRACEME): at the return of the call we replace -1 with 0.
catch syscall openat
commands 1
  silent
  python
import gdb
rsi = int(gdb.parse_and_eval("$rsi"))
path = gdb.selected_inferior().read_memory(rsi, 18).tobytes().split(b"\0")[0]
if int(gdb.parse_and_eval("$rax")) == -38 and path == b"/proc/self/status":
    gdb.selected_inferior().write_memory(rsi, b"lab/clean-status\0")
end
  continue
end
catch syscall ptrace
commands 2
  silent
  if $rax == -1
    set $rax = 0
  end
  continue
end
run
