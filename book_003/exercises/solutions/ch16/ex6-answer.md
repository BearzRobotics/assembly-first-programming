# Exercise 6 — what is in the initramfs

`gzip -dc out/initramfs.cpio.gz | cpio -tv` lists one file, `init`, with the size of `zig-out/bin/init` (the numbers depend on the
Zig version: the program is a static executable of a few kilobytes). An initial RAM filesystem is nothing more than a (compressed) cpio archive in the "newc" format; the kernel
unpacks it into memory and runs `/init`. There is no shell, no C library, no `/bin`: whatever `/init` needs it must contain or do itself.
