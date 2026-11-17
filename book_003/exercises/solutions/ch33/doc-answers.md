# Documentation exercise: file names in the UEFI specification

UEFI 2.11 section 13.3.1.2 (File Names; page 463 of the cached PDF `reference/manuals/vendor/uefi-2.11.pdf`): *"FAT 8.3 file names are
always stored as uppercase ASCII characters. LFN can either be stored as ASCII or UCS-2 characters and are stored case sensitive."* and
*"FAT defines that all files in a directory must have a unique name, and unique is defined as a case insensitive match."* (The same
section's note says the FAT32 specification allows UTF-16 but UEFI recognizes the UCS-2 subset.) `python3 doc_names.py`:

```text
1. '8.3 names are always stored as uppercase ASCII':  the entry of README.TXT on disk: b'README  TXT'
2. 'LFN ... are stored case sensitive':  the long-name entry before README~1.MD holds 'readme.md'
3. 'unique is a case insensitive match':  three spellings of one path give the same file: True
```

So `readme.md` cannot be a short name (it has lower case) and needs a long-name entry that keeps its case; `README.TXT` is stored
upper case and a lookup by `/readme.txt` finds it. The same section 13.3.1.2 says nothing about *how* FAT decides between FAT12, FAT16
and FAT32: the UEFI text on that page says the variant "is defined by the size of the media" and sends the reader to the FAT file system
specification, which this repository does not cache. The thresholds used in this chapter (4085 and 65525 clusters) come from `mkfs.fat`
and `fsck.fat` behaviour, which the checker reproduces: `mkfs.fat -F 16` on a medium with fewer clusters than that refuses with
"Not enough or too many clusters for filesystem".
