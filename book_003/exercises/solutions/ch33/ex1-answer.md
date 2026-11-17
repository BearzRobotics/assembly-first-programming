# Exercise 1: the boot sector of fat16.img

`python3 ex1_bpb.py`:

```text
total sectors: the 16-bit field is 0, so the 32-bit field at offset 32 is used
bytes per sector 512, sectors per cluster 4, reserved 4, fats 2, root entries 512
total sectors 65536, sectors per fat 64, root directory 32 sectors, data starts at sector 164
data clusters 16343: FAT16 (the type is decided by the count: below 4085 is FAT12, below 65525 is FAT16)
the boot sector's own type string says 'FAT16': informational, never used to decide
```

The number that decides the type is the **count of data clusters**, computed from the other fields; a file system with fewer than 4085
is FAT12, fewer than 65525 FAT16, otherwise FAT32. The text `FAT16` at offset 54 is a label for people. The 32 MiB image has 65,536
sectors, one more than a 16-bit field can hold, so the 16-bit total is 0 and the real count is in the 32-bit field: a classic trap for a
first reader. The numbers equal what `fsck.fat -n -v` prints (512 bytes per logical sector, 2048 bytes per cluster, 4 reserved sectors,
2 FATs of 16-bit entries, 64 sectors per FAT, 512 root entries, 16,343 data clusters) and what `imgtool identify` prints; `check_ch33.py`
compares them.
