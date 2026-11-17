# Appendix L — Filesystem and Partition Reference

The on-disk structures a storage program meets first: the MBR and GPT partition tables, and the headers of FAT and ext4, with the fields decoded from real images. Official sources: the *UEFI Specification 2.11* ([uefi-2.11.pdf](../../reference/manuals/vendor/uefi-2.11.pdf), chapter 5, GPT); Microsoft's FAT specification (not cached; the BPB fields below are checked on a real image); the ext4 documentation in the Linux kernel tree (`Documentation/filesystems/ext4/`, not cached); `man 8 sfdisk`, `man 8 mkfs.fat`, `man 8 mkfs.ext4`. Images are created in files by `samples/Makefile` with `sfdisk`, `mkfs.fat` and `mkfs.ext4` (no root, no mounting, no loop devices) and decoded by `samples/fsfields.py` with `struct`; `make test` re-reads them. Teaching chapters: [Chapter 10](../chapters/10-files-and-filesystems/README.md) (a small filesystem of our own, TFS1), [Chapter 11](../chapters/11-storage-and-block-devices/README.md) (block devices; MBR and GPT parsers compared with `sfdisk`), [Chapter 16](../chapters/16-understanding-the-boot-process/README.md) (reading the tables at boot).

<!-- diagrams: 1 -->

## L.1 Layout of a disk

```text
   LBA 0        MBR: boot code (446 bytes) + 4 partition entries (16 bytes each, offset 446) + 55 aa
   LBA 1        GPT header ("EFI PART") ──▶ entries array at LBA 2 (128 entries x 128 bytes, normally)
   LBA 34...    first usable sector ...              ...  last usable sector
   LBA N-33..   backup entries array
   LBA N-1      backup GPT header                    (a GPT disk keeps a "protective" MBR at LBA 0)
   sector = 512 bytes here (4096-byte logical sectors exist: read the size from the device, never assume)
```

## L.2 MBR

<!-- run: sh -c 'cd samples && python3 -I fsfields.py mbr' -->
```text
signature at 510: 55aa  partition table at 446, 4 entries x 16 bytes
entry 0: boot=0x00 type=0x83 first LBA=2048 sectors=32768
entry 1: boot=0x00 type=0x0c first LBA=34816 sectors=32768
```

Entry layout: byte 0 boot flag (`0x80` active), bytes 1–3 CHS start, byte 4 **type** (`0x83` Linux, `0x0c` FAT32 LBA, `0xee` GPT protective), bytes 5–7 CHS end, bytes 8–11 first LBA, bytes 12–15 sector count (little-endian). Four primary entries only; an "extended" partition chains the rest. `sfdisk` agrees with the bytes:

<!-- run: sh -c 'sfdisk -d samples/out/disk.img | grep -o "start=.*type=[0-9a-f]*" | tr -s " "' -->
```text
start= 2048, size= 32768, type=83
start= 34816, size= 32768, type=c
```

## L.3 GPT

<!-- run: sh -c 'cd samples && python3 -I fsfields.py gpt' -->
```text
signature: EFI PART revision 0x00010000 header size 92
my LBA 1, backup header LBA 32767, usable LBAs 2048..32734
entries at LBA 2: 128 entries of 128 bytes
header CRC-32 matches (zlib.crc32 of the 92 bytes with the field zeroed): True
entries array CRC-32 matches: True
entry 0 first/last LBA: (2048, 10239)
```

Header fields (SDM-style table in UEFI 2.11, section 5.3.2): signature, revision `0x00010000`, header size 92, header CRC-32 (computed with the CRC field zero), my LBA, alternate LBA, first and last usable LBA, disk GUID, entries LBA, number of entries, entry size, entries-array CRC-32. The CRC is the ordinary zlib/IEEE CRC-32, so `std.hash.Crc32.hash` in Zig and `zlib.crc32` in Python agree (Chapter 11 uses the first). Partition type GUIDs are mixed-endian on disk; the two used here, as `sfdisk` prints them:

<!-- run: sh -c 'sfdisk -d samples/out/gpt.img | grep -o "type=[0-9A-F-]*"' -->
```text
type=0FC63DAF-8483-4772-8E79-3D69D8477DE4
type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B
```

(`0FC63DAF-…` Linux filesystem, `C12A7328-…` EFI System Partition.)

## L.4 FAT (FAT16 shown)

<!-- run: sh -c 'cd samples && python3 -I fsfields.py fat; fsck.fat -n out/fat.img | tail -1' -->
```text
bytes/sector 512, sectors/cluster 4, reserved 4, FATs 2, root entries 512
label BOOK3 | fs type string at 54: FAT16 | signature at 510: 55aa
out/fat.img: 1 files, 0/16343 clusters
```

The BIOS parameter block starts at byte 11 (bytes per sector, sectors per cluster, reserved sectors, number of FATs, root entries…). The type string at byte 54 is *informational only*: the FAT variant is decided by the number of clusters, not by that text. Reading files needs the chain: root directory (fixed place on FAT12/16) → first cluster → FAT table entries until an end-of-chain marker. `mtools` (`mcopy`, `mdir`) works on image files without root, but is **not installed** on the machine that tested the chapters (`sudo apt install mtools`); Chapter 10 therefore parses the boot sector and shows an empty volume.

## L.5 ext4

<!-- run: sh -c 'cd samples && python3 -I fsfields.py ext4' -->
```text
superblock at byte 1024; magic at offset 56 = 0xef53; block size = 4096; blocks = 2048
```

The superblock is always 1024 bytes into the device; the magic `0xEF53` is at offset 56 within it; the block size is `1024 << s_log_block_size`. Features (`has_journal`, `extent`, `64bit`…) decide how to read the rest: `dumpe2fs -h IMAGE` lists them. A complete ext4 reader is outside this book; the small TFS1 of Chapter 10 has the same ideas (superblock, bitmap, inode table, directories) in a page of Zig.

## L.6 Checklist for a tool that touches disks

| Rule | Why |
|---|---|
| work on an image file in tests; never a real device | the tests here run without root and must never destroy data |
| read sector size from the device (`BLKSSZGET`) | 512 and 4096 both exist |
| validate every CRC and range before trusting a table | corrupt tables are the normal test case: [Chapter 11](../chapters/11-storage-and-block-devices/README.md) damages them on purpose |
| compare your parser with `sfdisk -J`, `fdisk -l`, `fsck.fat -v` | an independent implementation catches your own misreading |
