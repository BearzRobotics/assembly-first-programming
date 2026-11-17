# Exercise 1: where does partition 2 start, in bytes?

`disktool inspect out/gpt.img` says partition 2 starts at LBA 18432 and holds 22528 KiB. LBAs count 512-byte sectors, so it starts at byte
18432 x 512 = 9,437,184 (0x900000, exactly 9 MiB, because the partition table puts every partition on a 1 MiB boundary) and holds 45,056 sectors.
`dd if=out/gpt.img bs=512 skip=18432 count=45056` and `disktool extract out/gpt.img 2` produce the same bytes. `check_ch11.py` compares them.
