# Exercise 4: reading an image by hand

`out/demo.img` (built by `demo_tfs.sh`) has 1,024-byte blocks, 32 inodes, the inode table at blocks 3-4 and the data area from block 5.

1. Inode `n` lives at byte `3 * 1024 + (n - 1) * 64`. The root is inode 1 (offset 3072). `/notes` is inode 2 (created first), `/README` inode 3,
   `/notes/b.txt` inode 4, `/big.bin` inode 5.
2. The root directory's data block is `direct[0]` of inode 1, at inode offset +12. Its 32-byte entries give the names and inode numbers
   (`notes` -> 2, `README` -> 3, `big.bin` -> 5).
3. `/notes/b.txt` is inode 4: its size (+4) is 12 and `direct[0]` (+12) is the block that holds `bravo bravo\n`.
4. `/big.bin` (40,000 bytes) needs 40 blocks: 12 direct blocks and 28 through the indirect block, which is the block number stored at inode offset +60.

`check_ch10.py` recomputes every number above from the image bytes (not from the tool) and compares them with `tfs_read.py`.
