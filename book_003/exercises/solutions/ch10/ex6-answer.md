# Exercise 6: a lost directory entry

Zero the 32 bytes of the entry `README` in the root directory's data block (the block number is `direct[0]` of inode 1; the entry is the one whose name field
starts with `README`). The file's inode is still marked in use, its data block is still marked in use, but no directory entry reaches the inode any more.
`tfs fsck` reports two things for that one lost file, because it checks two independent structures: `inode 3: marked in use but no directory entry reaches it
(leaked)` (the inode bitmap against the tree) and `block N: marked in use but no inode owns it (leaked)` (the block bitmap against the blocks that the tree's inodes
own). One lost name, two leaks: an inode and the block it points to. `check_ch10.py` does exactly this to a copy of `out/demo.img` and looks for both messages.
