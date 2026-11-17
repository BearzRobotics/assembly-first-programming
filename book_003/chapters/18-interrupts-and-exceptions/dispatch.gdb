# Stop in the Zig dispatcher while the divide-error handler is about to run (QEMU was started frozen: -S).
set pagination off
set confirm off
set filename-display basename
file zig-out/bin/kernel
target remote 127.0.0.1:19631
hbreak isr.dispatch
continue
bt 2
p frame.vector
p/x frame.error_code
p/x frame.rip
info symbol frame.rip
x/2i frame.rip
p/x frame.cs
p/x frame.rflags
