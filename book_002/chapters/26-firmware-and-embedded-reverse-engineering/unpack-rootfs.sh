#!/bin/sh
# unpack-rootfs.sh - cut the squashfs section out of out/device.img (offset 0xa00, 4096 bytes, from the image's table), unpack it into out/rootfs and list the files.
set -e
rm -rf out/rootfs
./extract.sh out/device.img 0xa00 4096 out/rootfs.sqsh
unsquashfs -no-progress -d out/rootfs out/rootfs.sqsh >/dev/null
(cd out/rootfs && find . -type f | sort)
