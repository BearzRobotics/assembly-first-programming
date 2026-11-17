# Exercise 4: the deleted file

`python3 ex4_deleted.py`:

```text
deleted entry: first byte 0xE5, the rest of the alias is 'LDNOT~1.TXT', 22 bytes, first cluster 13
content: this file was deleted
```

Deleting a file changes the first byte of each of its directory entries to `0xE5`: the first letter of the alias is gone
(`OLD NOTES.TXT` was `OLDNOT~1.TXT`), the size and first cluster remain. The clusters are freed in the FAT, as a real file system frees them (the
fixture builder first kept them allocated, and `fsck.fat -n` reported one cluster that no file owns: an orphan, the damage a half-done
deletion leaves). The data is still in the data area but nothing links to it, so recovery means *guessing* that the file's clusters were
consecutive: right for a small file on a fresh disk (this one has a single cluster), wrong for a fragmented one. `imgtool` must not list the
file, and `ls` of its path says `no such file or directory`; the control `imgtool-deleted` lists it as `_LDNOT~1.TXT`.
