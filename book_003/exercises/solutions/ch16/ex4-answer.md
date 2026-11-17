# Exercise 4 — a third partition table

For a table with three partitions (a Linux one at sector 2048, swap `0x82` at 4096, a bootable Linux one at 8192) `diskinfo`
prints three `MBR partition N: type ..` lines whose `first` and `sectors` values are the `start` and `size` of `sfdisk -d`, with
`active` on the bootable one. The two tools agree because both read the same four 16-byte entries at offset 446. The
test in `check_ch16.py` builds the image, runs both tools, and compares every number.
