# Chapter 20, exercise 6: swallowing

With `handle SIGSEGV nopass`, GDB reports `Program received signal SIGSEGV` at `crash_write+20` (`0x1400015eb`), and after `continue` reports it again at the *same* instruction: the faulting instruction is re-executed and faults again, and the program's handler never runs. "Handled" for a debugger means the state was changed (or the exception was passed on); ignoring it re-runs the fault. Evidence: `gdb/s7-swallow.gdb`.
