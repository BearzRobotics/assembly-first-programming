# Stop in the kernel's Zig dispatcher when the page-fault scenario raises its exception (QEMU was started frozen with -S).
set pagination off
set confirm off
set debuginfod enabled off
file ../18-interrupts-and-exceptions/zig-out/bin/kernel
target remote 127.0.0.1:19971
hbreak isr.dispatch
continue
p frame.vector
p/x frame.error_code
info symbol frame.rip
p/x $cr2
