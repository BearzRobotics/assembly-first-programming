# Exercise 5: is it FAT12, FAT16 or FAT32?

The label `FAT16   ` in the boot sector is informative only. The type is decided by the number of data clusters (Microsoft's FAT specification):
fewer than 4,085 is FAT12, fewer than 65,525 FAT16, otherwise FAT32. For `out/esp.fat` (8 MiB, 2 sectors per cluster, 2 reserved sectors, two FATs of 32 sectors,
512 root entries = 32 sectors): the data area starts at sector 2 + 64 + 32 = 98, data sectors = 16,384 - 98 = 16,286, clusters = 16,286 / 2 = 8,143, which is FAT16. `fsck.fat -v` prints the same
count. Experiment (in the checker): overwrite the label with `FAT32   ` in a copy; `fsck.fat -v -n` still reports "16 bit entries".
