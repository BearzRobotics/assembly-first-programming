# Exercise 5: read the boot information the loader built, from the debugger. Run with the chapter's ex5.py (it starts QEMU frozen).
set pagination off
set confirm off
set filename-display basename
file zig-out/bin/kernel
target remote 127.0.0.1:19611
hbreak kmain
continue
p/x *info
p info.mmap_count
x/s info.cmdline
x/3gx info.mmap
