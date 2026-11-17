# Exercise 1: system calls for a 1 MiB file

`python3 ex1_reads.py` (strace on `zcat` over a file of 1,048,572 bytes made of 87,381 numbered lines):

```text
zcat     reads of the file: 17 (request sizes [65536]), writes to standard output: 16
zcat -n  reads of the file: 17 (request sizes [65536]), writes to standard output: 26
cat      reads of the file: 5 (request sizes [262144]), writes to standard output: 4
```

- 16 reads return data (15 full 64 KiB chunks and one of 65,532 bytes) and the 17th returns 0: the end of the file.
- Plain `zcat` makes one write per 64 KiB: the output buffer is the same size as the input chunk, so each full chunk is flushed
  when the next arrives, plus the final partial one: 16 writes.
- With `-n` each line gains the 7 bytes of its number (87,381 x 7 = 611,667 bytes), so the output is 1,660,239 bytes: 26 buffer
  flushes. The extra writes are the price of the numbers, not of a smaller buffer.
- GNU `cat` asks for 256 KiB at a time: 4 data reads and 4 writes. The program is not wrong with 64 KiB, but a larger buffer
  divides by four the number of calls; choose the buffer for the job and measure.
