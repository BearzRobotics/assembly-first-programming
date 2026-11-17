# Stop at the first instruction of the boot sector and look at what the BIOS left behind.
set pagination off
set confirm off
target remote 127.0.0.1:19502
hbreak *0x7c00
continue
info registers rip cs
p/x $dl
x/8xb 0x7c00
x/2xb 0x7dfe
