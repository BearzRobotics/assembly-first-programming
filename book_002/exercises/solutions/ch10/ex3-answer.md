# Chapter 10, exercise 3 - the first byte of the line

```console
$ python3 watchlog.py out/recfilter out/recfilter_key 0x4012cd samples/records.txt 5
 #  access          pc  in
 1  read      0x4012f9  handle_line      skipping leading spaces: cmp al,0x20
 2  read      0x401324  handle_line      finding the end of the word: test al,0xdf (space or zero)
 3  read      0x401247  copy_name        the copy reads word[0][0], which IS line[0]
 4  write            -  libc             the next fgets overwrites the line with the next record
 5  read      0x4012f9  handle_line      the tokenizer starts on the new record
```

The picture of "the line is a buffer that is split in place" gets two corrections. The first byte is read **by `copy_name` itself**, not only by the tokenizer, because `word[0]` is a pointer *into* the line: the "copy" reads the original. And the buffer is **reused**: after `handle_line` returns, `main`'s next `fgets` (inside libc) writes into the same bytes. Anything that wanted to keep the name past the next record had to copy it, and the program does (into `rec.name`, which is on `handle_line`'s own frame). The `pc` of the libc write is not printed: it depends on the C library. `check_ch10.py` re-derives the table.
