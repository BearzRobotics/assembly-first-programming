# Exercise 2: a chain through the FAT

`python3 ex2_chain.py`:

```text
the root directory is 1 clusters long
size 150000 bytes, 293 clusters of 512 bytes, first cluster 25, 293 fragments
the first five clusters: [25, 27, 29, 31, 33]
reassembled file equals the original: True
```

150,000 / 512 = 292.97, so 293 clusters. The fixture builder stored `/big.bin` in every second free cluster on purpose, so no two
clusters of the file are neighbours: 293 fragments. A reader that assumes a file's clusters are consecutive (the control
`imgtool-contiguous`) reads the file's first cluster correctly and then the *wrong* ones, and prints 150,000 bytes of somebody else's
data; the acceptance suite catches it on `cat` of this file and of the multi-cluster files of the FAT12 and FAT32 images.
