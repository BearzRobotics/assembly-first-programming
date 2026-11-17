# Stop the loader just after it has checked the kernel's ELF header (QEMU was started frozen: -S).
set pagination off
set confirm off
set filename-display basename
file zig-out/bin/loader
target remote 127.0.0.1:19601
hbreak main.zig:73
continue
bt
x/4xb 0x20000
x/gx 0x20018
x/hd 0x20038
