# Chapter 1, exercise 1: two tools, three questions

`file hello-secret` says: a 64-bit Linux executable for x86-64, **dynamically linked**, **not stripped**. `strings hello-secret` (73 lines on this build) has, among section and symbol names, the lines `usage: hello-secret PASSPHRASE`, `open-sesame`, `The door opens.` and `The door stays shut.`, and the library function names `puts` and `strcmp`.

Three good next questions (yours may differ; what matters is that each names a tool):

1. *Is `open-sesame` the thing the program compares its input with?* `ltrace` (it shows the arguments of `strcmp`), or `gdb` at the call.
2. *What does the program do for an input it does not expect?* Run it (no argument, one argument) and read the exit status.
3. *Does it use files or the network?* `strace` (every system call it makes).

`check_ch01.py` verifies the facts in the first paragraph against the binary.
