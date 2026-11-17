#!/bin/bash
# mkinitramfs.sh: pack zig-out/bin/init as /init of an initial RAM filesystem: a gzip-compressed "newc" cpio archive.
# (An initramfs is just a cpio archive the kernel unpacks into memory and runs /init from.)
cd "$(dirname "$0")" || exit 2
rm -rf out/initramfs && mkdir -p out/initramfs
cp zig-out/bin/init out/initramfs/init
(cd out/initramfs && echo init | cpio -o -H newc --quiet | gzip -n > ../initramfs.cpio.gz)
