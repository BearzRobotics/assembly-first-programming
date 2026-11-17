# Exercise 4: why 2048?

Every partition here starts at a multiple of 2048 sectors = 1 MiB. 4096-byte physical sectors, flash erase blocks and RAID stripes are all
divisors of 1 MiB, so a file system whose first block is aligned to the partition start is aligned to the device. A partition that began at
sector 63 (the DOS habit) makes every 4 KiB file-system block straddle two physical sectors: every write becomes a read-modify-write.
`sgdisk -p out/gpt.img` prints "Partitions will be aligned on 2048-sector boundaries": the tool's default, which `disktool` copies.
