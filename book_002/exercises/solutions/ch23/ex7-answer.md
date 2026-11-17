# Chapter 23, exercise 7: deflate

`python3 zpk.py -x out/wild.zpk /tmp/x` extracts `readme.txt`: the sentence "This archive uses a method the writer does not know." six times
(318 bytes) stored in **63** bytes. The first two stored bytes are `78 da`: `0x78` says deflate with a 32 KB window; the second
byte's top two bits (`11`) are the compression-level hint **"maximum compression, slowest"**, which is what `zlib.compress(data, 9)` writes.
(Level 6, the default, writes `78 9c`; level 1 writes `78 01`: the checker shows all three.)
