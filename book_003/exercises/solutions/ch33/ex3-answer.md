# Exercise 3: a long name on disk

`python3 ex3_lfn.py`:

```text
2 long-name entries (orders ['0x42', '0x1']), then the short entry 'LONGFI~1TXT'
checksum of the short name 212, stored in the long-name entries [212]
the name, 13 characters to an entry, ended by NUL and padded with FFFF: 'Long File Name.txt'
```

"Long File Name.txt" has 18 characters, 13 to an entry: two entries. They come **before** the short entry, last piece first (`0x42`:
order 2 with the flag `0x40` meaning "last in the sequence"; then `0x01`). The short entry is the alias `LONGFI~1.TXT`; the one-byte
checksum of its 11 bytes is stored in every long-name entry (212), and a reader that finds a different checksum must distrust the
long name (the short entry was changed by a program that does not know about long names). The characters are UTF-16 in three
groups of bytes (offsets 1, 14 and 28 of the entry); after the last character a NUL, then 0xFFFF padding.
