# Chapter 8, exercise 5: leaving the signal reset out

With the call to `reset_signals_like_exec()` commented out in `main.zig`, `gdb --version` run under that `eload` prints warnings of the form

    warning: Found custom handler for signal 4 (Illegal instruction) preinstalled.

for the signals the Zig runtime installed handlers for, plus `Some signal dispositions inherited from the environment (SIG_DFL/SIG_IGN) won't be propagated to spawned programs.` With the call in place there is no warning.

Why the guest notices: a freshly `exec`ed program never has a handler installed (`execve(2)`: "The dispositions of any signals that are being caught are reset to the default"). gdb inspects its own signal dispositions at start-up to decide what to pass on to programs it debugs; the handlers it finds are leftovers of a program that no longer exists, whose handler code is not even needed any more.

`check_ch08.py` builds the variant in a temporary directory (the chapter's sources are not touched) and checks both outputs.
