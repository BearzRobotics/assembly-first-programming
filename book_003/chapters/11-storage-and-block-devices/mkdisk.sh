#!/bin/sh
# Build the two disk images of the chapter, the same way every time (fixed seeds, fixed times, mkfs.fat --invariant).
#   out/gpt.img  32 MiB, GPT: partition 1 "ESP" (8 MiB, FAT16), partition 2 "root" (TFS1 from Chapter 10)
#   out/mbr.img  32 MiB, MBR: partition 1 FAT16 (8 MiB), partition 2 Linux (empty)
set -e
T=./zig-out/bin/disktool
TFS=../10-files-and-filesystems/zig-out/bin/tfs
mkdir -p out
rm -f out/gpt.img out/mbr.img out/esp.fat out/root.tfs
mkfs.fat -C -F 16 -s 2 -n BOOT --invariant out/esp.fat 8192 >/dev/null 2>&1
printf 'hello from the root partition\n' > out/hello.txt
$TFS mkfs --time 1700000000 out/root.tfs 22528 128 >/dev/null
$TFS mkdir --time 1700000001 out/root.tfs /etc
$TFS put --time 1700000002 out/root.tfs out/hello.txt /etc/hello.txt
$T create out/gpt.img 32 --gpt --seed 7 efi:8:ESP linux:rest:root >/dev/null
$T inject out/gpt.img 1 out/esp.fat
$T inject out/gpt.img 2 out/root.tfs
$T create out/mbr.img 32 --mbr fat16:8 linux:rest >/dev/null
$T inject out/mbr.img 1 out/esp.fat
