# The first state of the machine, before it has run one instruction (QEMU was started with -S).
set pagination off
set confirm off
set filename-display basename
target remote 127.0.0.1:19501
info registers rip cs
x/5xb 0xfffffff0
