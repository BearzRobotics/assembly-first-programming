# unpack.gdb - let a packed program unpack itself, then dump its memory (section 27.4).
#   gdb -q -batch -x unpack.gdb --args out/keycheck_bent ember-37
# The packer's stub decompresses the original program into memory and jumps to it. The first system call the ORIGINAL program makes (here: write,
# for the first line it prints) comes after that, so we stop there and the original's code and data are in memory.
set pagination off
set confirm off
set debuginfod enabled off
catch syscall write
run
dump binary memory out/dump_text.bin 0x401000 0x486000
dump binary memory out/dump_rodata.bin 0x486000 0x4b0000
kill
