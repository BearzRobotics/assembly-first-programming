# Exercise 5: the largest file

An inode has 12 direct block numbers and one indirect block of 1,024 / 4 = 256 block numbers, so a file has at most 12 + 256 = 268 blocks of 1,024 bytes:
268 x 1,024 = **274,432 bytes**. (Not 268,288: that figure comes from multiplying 268 by 1,000 and 288 by mistake when the chapter was drafted; the test
`check_ch10.py` found it, which is what the test is for.) A put of exactly 274,432 bytes succeeds; one byte more is refused with `FileTooBig` before anything is
written, so the image is unchanged. The refusal comes from `put` itself (`data.len > max_file_size`), ahead of every allocation.
