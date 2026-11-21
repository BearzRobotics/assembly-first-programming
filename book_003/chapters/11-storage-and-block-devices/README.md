# Chapter 11 — Storage and Block Devices

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 10](../10-files-and-filesystems/README.md) (the system-call layer `sys.zig`, `statx`, and TFS1), [Book 1, Chapter 21](../../../book_001/chapters/21-files/README.md) (files from assembly), [Book 2, Chapter 24](../../../book_002/chapters/24-reverse-engineering-binary-file-formats/README.md) (reading a binary format field by field: this chapter's formats are standards, not inventions) and [Book 1, Chapter 28](../../../book_001/chapters/28-uefi/README.md) (UEFI, whose firmware reads the structures of section 11.5 to find the system partition). Tools: `sfdisk`, `sgdisk`, `fdisk` and `mkfs.fat`/`fsck.fat` from the Ubuntu packages `fdisk`, `gdisk` and `dosfstools`; QEMU is not needed.

**By the end of this chapter you can:**
- Say what a sector, a block and a request are, and what a block device offers a program that a file does not (and the reverse).
- Read and write an MBR partition table and a GPT by hand, including the checksums and the backup copy, and check your result against `sfdisk`, `sgdisk` and `fdisk`.
- Create a disk image, partition it, put file systems in the partitions (FAT16 from `mkfs.fat`, TFS1 from Chapter 10), and read them back.
- Say how a FAT file system's type is *really* decided, and why the label in the boot sector is not it.
- Open a block device or use `O_DIRECT`, say what each demands, and say what happens without the privilege.
- Build `disktool`, a small disk-image inspection utility, and test it against the system's own tools and against damage.

A file system (Chapter 10) assumes a device that stores numbered blocks. This chapter is about the device: what it offers, how a disk is divided into partitions so that several file systems and operating systems can share it, and what a program has to do to talk to it directly. Everything is done on **disk images**, ordinary files that have the same layout as a disk, so that nothing needs privileges and nothing can harm a real disk.

**A rule for this chapter.** Only images. The one real device the chapter touches is opened read-only and, as an ordinary user, is refused: that refusal is part of the lesson.

## 11.1 What a storage device offers

A modern storage device (a hard disk, an SSD, an NVMe drive, a USB stick, a virtual disk in a VM) presents the same interface to software: an array of fixed-size **sectors**, addressed by a number, the **logical block address** (LBA). You can read sector 17 and write sector 5,000; you cannot read half a sector or insert a byte. The classic sector is 512 bytes; many devices use 4,096 bytes internally (the **physical** sector) and present 512-byte logical sectors for compatibility, which matters for alignment (section 11.6).

Between your program and the device are several layers, and each one changes what "read 100 bytes" means:

```text
   program        read(fd, buf, 100)
      |
   file system    which blocks hold bytes 0..99 of this file?        (Chapter 10)
      |
   page cache     is that block already in memory?
      |
   block layer    merge and queue requests: "read sectors 2048..2055"
      |
   driver         NVMe command, SATA command, virtio request ...
      |
   device         flash chips, a spinning platter, a file on the host
```

A **block device node** (`/dev/nvme0n1`, `/dev/sda`, `/dev/loop0`) lets a program skip the file system and talk to the block layer: the whole device is one big file of sectors. That is how `mkfs`, `fdisk` and every disk tool work; and it is why the node is protected.

## 11.2 A device and a file look alike

`blk.zig` is the book's view of a block device: an array of 512-byte sectors, read and written by LBA with `pread` and `pwrite`, with a counter of the requests it makes.

<!-- listing: src/blk.zig:10-37 -->
```zig
pub const Dev = struct {
    fd: sys.Fd,
    sectors: u64,
    reads: u64 = 0,
    writes: u64 = 0,

    pub fn open(path: [:0]const u8, writable: bool) !Dev {
        const fd = try sys.open(path, .{ .ACCMODE = if (writable) .RDWR else .RDONLY, .CLOEXEC = true }, 0);
        errdefer sys.close(fd);
        return .{ .fd = fd, .sectors = try sizeInSectors(fd) };
    }
    pub fn close(d: *Dev) void {
        sys.close(d.fd);
    }
    /// Read `buf.len / 512` sectors starting at `lba`. buf.len must be a multiple of the sector size.
    pub fn read(d: *Dev, lba: u64, buf: []u8) !void {
        std.debug.assert(buf.len % sector_size == 0);
        if (lba + buf.len / sector_size > d.sectors) return error.EINVAL;
        try sys.preadAll(d.fd, buf, lba * sector_size);
        d.reads += 1;
    }
    pub fn write(d: *Dev, lba: u64, buf: []const u8) !void {
        std.debug.assert(buf.len % sector_size == 0);
        if (lba + buf.len / sector_size > d.sectors) return error.EINVAL;
        try sys.pwriteAll(d.fd, buf, lba * sector_size);
        d.writes += 1;
    }
};
```

The same code works on a disk image (a regular file) and on a block device node, because both answer `pread` and `pwrite`. Only the *size* is found differently: a regular file has `st_size`, a block device reports zero there and must be asked with the ioctl `BLKGETSIZE64`.

`disktool blkinfo` asks. On the image of this chapter (`out/gpt.img`, built by `mkdisk.sh`: 32 MiB, GPT, two partitions):

<!-- run: ./zig-out/bin/disktool blkinfo out/gpt.img -->
```console
$ ./zig-out/bin/disktool blkinfo out/gpt.img
out/gpt.img: regular file
  size: 33554432 bytes = 65536 sectors of 512
  st_blksize (the preferred I/O size the file system suggests): 4096
```

On this machine's first NVMe drive, as an ordinary user (not checked by the prose test, because the answer depends on the machine and the user):

```console
$ ./zig-out/bin/disktool blkinfo /dev/nvme0n1
/dev/nvme0n1: cannot open (EACCES); the node is a block device, major 259 minor 0, mode 660
```

The node exists, it is a block device, major 259 (the extended-device major), and its mode is `0660`: owner `root`, group `disk` (Chapter 12 builds the tool that explains such a line). Opening it is refused to a user who is not in the group; being in the group is enough to *destroy the disk*, which is why membership is not handed out lightly. This book never needs it: a disk image behaves identically.

## 11.3 Sectors, blocks and requests

A **sector** is the device's unit; a **block** is the file system's unit (TFS1 uses 1,024 bytes = 2 sectors; ext4 usually 4,096 = 8). A file system reads and writes whole blocks, so a 1-byte change costs a block. And a **request** is one call to the device: reading 1 MiB can be 2,048 requests of one sector or 16 of 128 KiB. The exercise on request counts (exercise 6) makes it exact; the lesson is that *batching* is the first optimisation of every storage program.

```text
   one request per sector                      one batch
   +-------+ +-------+ +-------+                 +-----------------------------+
   | read  | | read  | | read  | ...             | read 0 | read 1 | ... read 7 |  1 submission
   | LBA 0 | | LBA 1 | | LBA 2 |                 +-----------------------------+
   +-------+ +-------+ +-------+
   8 system calls, 8 round trips               1 system call, the device sees 8 requests together
```

The calls here are `pread`/`pwrite`, one request each. Linux also offers `io_uring`: you place many requests in a queue shared with the kernel and submit them with **one** system call. Zig 0.17.1's standard library has `std.os.linux.IoUring`; `uring.zig` reads the first eight sectors of an image both ways and compares:

```console
$ ./zig-out/bin/uring out/gpt.img 8
pread: 8 sectors, 8 system calls
io_uring: 8 requests submitted by one io_uring_enter call, all completed
contents identical: yes
```

(From one run; the program prints `not available here` on a kernel or sandbox without `io_uring`, and `test_ch11.py` accepts both. A first draft of the program queued a blank entry by mistake: it showed up as a read that "completed" with result 0, the kernel's `NOP`. The completion's result field, which is the byte count or a negative errno, is the thing to check on every request.)

## 11.4 MBR: the 1983 partition table

A **partition table** divides a disk into regions (partitions), each of which holds one file system, or swap, or another operating system. The first table, from the IBM PC era, lives in **sector 0**: the **master boot record**.

```text
 sector 0 (512 bytes)
 byte 0                                  440 444  446                              510
 +-------------------------------------------+----+---------+---------+---------+---------+------+
 | boot code (BIOS runs this, Chapter 16)    |disk| entry 1 | entry 2 | entry 3 | entry 4 | 55AA |
 |                                           |id  | 16 bytes| 16 bytes| 16 bytes| 16 bytes|      |
 +-------------------------------------------+----+---------+---------+---------+---------+------+

 one entry (16 bytes):
 +--------+-------------+------+-------------+-----------+-----------+
 | status | CHS first   | type | CHS last    | first LBA | sectors   |
 | 1 byte | 3 bytes     | 1    | 3 bytes     | 4 (LE)    | 4 (LE)    |
 +--------+-------------+------+-------------+-----------+-----------+
```

Four entries and a two-byte signature, `55 aa`: that is the whole format. The **type** byte says what the partition holds (`0x83` Linux, `0x0e` FAT16, `0x07` NTFS, `0xee` GPT protective, `0xef` EFI System). The first LBA and the sector count are 32-bit, so an MBR cannot describe anything beyond 2^32 sectors, 2 TiB of 512-byte sectors, and has four partitions. The three-byte **CHS** fields (cylinder, head, sector) are the addressing of 1980s disks and are still written, and still wrong for big disks: the largest value that fits is the saturated `ff ff ff`, which means "look at the LBA".

`part.zig` reads and writes both formats. The MBR builder is short:

<!-- listing: src/part.zig:97-105 -->
```zig
fn chs(lba: u64) [3]u8 {
    const spt = 63;
    const heads = 255;
    const c = lba / (spt * heads);
    if (c > 1023) return .{ 0xfe, 0xff, 0xff };
    const h = (lba / spt) % heads;
    const s = lba % spt + 1;
    return .{ @intCast(h), @intCast(s | ((c >> 2) & 0xc0)), @intCast(c & 0xff) };
}
```

<!-- listing: src/part.zig:138-154 -->
```zig
pub fn parseMbr(sec: *const [sector]u8, out: *[4]Part) MbrError!usize {
    if (sec[510] != 0x55 or sec[511] != 0xaa) return error.NoSignature;
    var n: usize = 0;
    for (0..4) |i| {
        const e = sec[446 + 16 * i ..][0..16];
        const t = e[4];
        if (t == 0) continue;
        out[n] = .{
            .index = @intCast(i + 1),
            .first = std.mem.readInt(u32, e[8..12], .little),
            .sectors = std.mem.readInt(u32, e[12..16], .little),
            .mbr_type = t,
            .bootable = e[0] == 0x80,
        };
        n += 1;
    }
    return n;
```

`disktool create` builds images from a specification (`TYPE:MIB[:NAME]`, sizes in MiB, `rest` for "the remaining space"). The MBR image of the chapter has a FAT16 partition and an empty Linux one:

<!-- run: ./zig-out/bin/disktool inspect out/mbr.img -->
```console
$ ./zig-out/bin/disktool inspect out/mbr.img
out/mbr.img: 65536 sectors of 512 bytes
sector 0: boot signature 55 aa
partition table: mbr
 #  type                       first      last      KiB  holds
 1  FAT16                       2048     18431     8192  FAT16
 2  Linux                      18432     65535    23552  empty (all zero)
```

Check the bytes yourself. Partition 1 starts at LBA 2,048 (1 MiB) and has 16,384 sectors (8 MiB):

<!-- run: xxd -s 446 -l 32 out/mbr.img -->
```console
$ xxd -s 446 -l 32 out/mbr.img
000001be: 0020 2100 0e25 2401 0008 0000 0040 0000  . !..%$......@..
000001ce: 0025 2501 8314 1004 0048 0000 00b8 0000  .%%......H......
```

The first entry is `00 | 20 21 00 | 0e | 25 24 01 | 00 08 00 00 | 00 40 00 00`: not bootable; the first sector in CHS (head 0x20 = 32, sector 0x21 = 33, cylinder 0: LBA 2,048 is 32 heads x 63 sectors plus 32); type `0e`, FAT16 with LBA addressing; the last sector in CHS (head 37, sector 36, cylinder 1, the cylinder number's high bits sharing the sector byte); then `00 08 00 00` = 2,048 and `00 40 00 00` = 16,384 in little-endian. The second entry, on the next line of the dump, starts `00 25 25 01 83`: type `0x83`, Linux.

## 11.5 GPT: the replacement

The GUID Partition Table (part of the UEFI specification, section 5 of the 2.11 edition) fixes the MBR's limits: 64-bit LBAs, 128 partitions by default, names, unique GUIDs, **checksums**, and a **backup copy** at the end of the disk.

```text
 LBA 0         +--------------------------------------------------------------------+
               | protective MBR: one entry of type EE covering the whole disk       |
 LBA 1         +--------------------------------------------------------------------+
               | primary header: "EFI PART", usable range, disk GUID, pointer to    |
               | the array, CRC-32 of the array, CRC-32 of itself                   |
 LBA 2..33     +--------------------------------------------------------------------+
               | primary entry array: 128 entries x 128 bytes = 16 KiB              |
 LBA 34..      +--------------------------------------------------------------------+
               | usable space: the partitions                                       |
 LBA N-33..    +--------------------------------------------------------------------+
               | backup entry array: an identical copy                              |
 LBA N-1       +--------------------------------------------------------------------+
               | backup header: my_lba and alternate_lba swapped                    |
               +--------------------------------------------------------------------+
```

`inspect` reads the table the way firmware does and prints what it checks:

<!-- run: ./zig-out/bin/disktool inspect out/gpt.img -->
```console
$ ./zig-out/bin/disktool inspect out/gpt.img
out/gpt.img: 65536 sectors of 512 bytes
sector 0: boot signature 55 aa
sector 0 holds a protective MBR (type ee): this is a GPT disk
GPT header at LBA 1: revision 10000, header crc ok, disk GUID F5790376-63F2-46B2-89C4-227C625B3877
  usable LBAs 34..65502, 128 entries of 128 bytes at LBA 2, backup header at LBA 65535
  entry array crc ok
backup header at LBA 65535: crc ok, entry array identical to the primary
partition table: gpt
 #  type                       first      last      KiB  holds
 1  EFI System                  2048     18431     8192  FAT16  "ESP"
 2  Linux filesystem           18432     63487    22528  TFS1  "root"
```

Several details are worth the time. **The header CRC** is a CRC-32 over the first 92 bytes with the CRC field itself set to zero while computing: the code that builds it (`buildGptHeader`) and the code that checks it (`parseGptHeader`) both do exactly that. **GUIDs** are stored *mixed-endian*: the first three fields little-endian, the last two as written, so the EFI System Partition type GUID `C12A7328-F81F-11D2-BA4B-00A0C91E6D4F` begins on disk with the bytes `28 73 2a c1`:

<!-- run: xxd -s 1024 -l 32 out/gpt.img -->
```console
$ xxd -s 1024 -l 32 out/gpt.img
00000400: 2873 2ac1 1ff8 d211 ba4b 00a0 c91e 6d4f  (s*......K....mO
00000410: 3d91 ae2a 001a 2c4e 949e 4efa ddc8 0f2c  =..*..,N..N....,
```

(That is the first entry of the array, at LBA 2: the type GUID.) The unit test of `part.zig` pins the same fact: `type_efi[0]` is `0x28`, `type_efi[3]` is `0xc1`.

**The usable range.** The first usable LBA is 34 (the protective MBR, the header, and the 32 sectors of the array) and the last is `N - 34` (the 32 sectors of the backup array and the backup header): for this 65,536-sector image, 34 to 65,502. And **the protective MBR** is a normal MBR with a single partition of type `0xee` starting at LBA 1 and spanning the disk:

<!-- run: xxd -s 446 -l 16 out/gpt.img -->
```console
$ xxd -s 446 -l 16 out/gpt.img
000001be: 0000 0200 ee14 1004 0100 0000 ffff 0000  ................
```

**Check against the tools that matter.** If our bytes are right, the system's own tools accept them and report the same numbers. They do:

<!-- run: sgdisk -p out/gpt.img -->
```console
$ sgdisk -p out/gpt.img
Disk out/gpt.img: 65536 sectors, 32.0 MiB
Sector size (logical): 512 bytes
Disk identifier (GUID): F5790376-63F2-46B2-89C4-227C625B3877
Partition table holds up to 128 entries
Main partition table begins at sector 2 and ends at sector 33
First usable sector is 34, last usable sector is 65502
Partitions will be aligned on 2048-sector boundaries
Total free space is 4029 sectors (2.0 MiB)

Number  Start (sector)    End (sector)  Size       Code  Name
   1            2048           18431   8.0 MiB     FFFF  ESP
   2           18432           63487   22.0 MiB    8300  root
```

<!-- run: sfdisk -d out/gpt.img | head -8 -->
```console
$ sfdisk -d out/gpt.img | head -8
label: gpt
label-id: F5790376-63F2-46B2-89C4-227C625B3877
device: out/gpt.img
unit: sectors
first-lba: 34
last-lba: 65502
sector-size: 512
```

(Those are the Ubuntu `gdisk` and `fdisk` packages; the exact wording of their output changes between versions, which is why `test_ch11.py` compares numbers, not text: partition starts and sizes, the GUIDs, the name, and "no errors" from `sfdisk --verify` and `sgdisk -v`.) `disktool` chose the GUIDs from a seed, so that the image is identical on every machine.

## 11.6 Disk images and alignment

A disk image is a file. `disktool create` makes it with `ftruncate`, so the file is **sparse**: 32 MiB long and almost nothing stored until something is written.

```console
$ ls -ls out/mbr.img | awk '{print "blocks " $1 " (KiB allocated)  size " $6 " bytes"}'
blocks 8196 (KiB allocated)  size 33554432 bytes
```

(One run on btrfs, not checked: how many blocks a sparse file occupies depends on the file system, and 8196 is 8 MiB plus the file system's own overhead. The 8 MiB are what `inject` wrote for the FAT partition; the rest is holes.)

```text
 byte 0       1 MiB                   9 MiB                                     32 MiB
 +-----------+------------------------+-------------------------------------------+------+
 | MBR/GPT   | partition 1: FAT16     | partition 2: TFS1 (or empty Linux)        | GPT  |
 | + gap     | LBA 2048..18431 (8 MiB)| LBA 18432..63487                          | backup|
 +-----------+------------------------+-------------------------------------------+------+
 LBA 0       2048                     18432                                       65535
```

Every partition `disktool` makes starts at a multiple of 2,048 sectors, 1 MiB. That is the habit of every partitioning tool of the last fifteen years and it has a reason (exercise 4): a physical sector of 4 KiB, a flash erase block of several MiB and a RAID stripe are all divisors of a power-of-two multiple of 1 MiB, so a file system block that is aligned within its partition is aligned on the device. The older habit of starting at sector 63 made every 4 KiB block straddle two physical sectors, so every write became a read-modify-write.

`extract` and `inject` copy a partition out to a file and back. They are how a file system built by a tool that knows nothing about partitions (`mkfs.fat` on a file, `tfs mkfs`) goes into the right place. Run through `mkdisk.sh`, the chapter's images are built the same way every time:

<!-- run: sha256sum out/gpt.img out/mbr.img | cut -c1-16 -->
```console
$ sha256sum out/gpt.img out/mbr.img | cut -c1-16
91a426049e4770f2
2a32da95775b711b
```

(Pinned by its first 16 hex digits; the full digest depends on `mkfs.fat`'s `--invariant` option, which fixes the volume ID and the creation time, and on dosfstools 4.2.)

## 11.7 What is inside a partition

`inspect` has a column, "holds", that looks at the first 4 KiB of each partition and names what it finds: `FAT16`, `TFS1`, `ext2/3/4`, `NTFS`, or "empty (all zero)". These are **signatures, not guarantees**: a magic number at a known offset is how `file(1)` and `blkid` work, and a partition can lie.

The two file systems of the GPT image are the FAT16 of `mkfs.fat` (partition 1) and the TFS1 of Chapter 10 (partition 2). FAT is the file system UEFI requires for the system partition, and its first sector, the **BIOS Parameter Block**, says where everything is:

```text
 partition start
 +----------+-------------------+------------------+----------------+--------------------------------+
 | boot     | reserved sectors  | FAT 1 | FAT 2    | root directory | data area: clusters 2, 3, 4 ...|
 | sector   | (here 2 in all)   | (32 sectors each)| (512 entries)  | (2 sectors each in this image) |
 +----------+-------------------+------------------+----------------+--------------------------------+
 sector 0    sector 2            sector 2.. 66       sector 66        sector 98
```

`disktool fat` reads it and computes the regions:

<!-- run: ./zig-out/bin/disktool fat out/gpt.img 1 -->
```console
$ ./zig-out/bin/disktool fat out/gpt.img 1
OEM name            "mkfs.fat"
bytes per sector    512
sectors per cluster 2
reserved sectors    2
number of FATs      2
root dir entries    512
total sectors       16384
sectors per FAT     32
first FAT at sector 2
root directory at   66
data area at sector 98
data clusters       8143
type by cluster count: FAT16
```

The line to remember is the last. A file system called "FAT16" is not decided by the text `FAT16   ` in the boot sector. The Microsoft FAT specification says the type is **decided by the number of data clusters**: fewer than 4,085 is FAT12, fewer than 65,525 is FAT16, anything more is FAT32. Exercise 5 overwrites the label with `FAT32   ` and shows that `fsck.fat` still reads FAT16. The program computes the number the way the specification says; `test_ch11.py` compares each field with what `fsck.fat -v` prints for the same file.

The same partition table holds a TFS1 file system in partition 2: `tfs fsck` accepts the extracted partition, and `tfs get` returns the file that was put in it, so the chain *file system -> partition -> disk image* is closed in both directions.

## 11.8 Talking to the device directly

Two things bypass the usual path: opening the device node, and `O_DIRECT`.

**The device node.** `open("/dev/nvme0n1", O_RDONLY)` is allowed only if the node's mode and ACL permit it (section 11.2). Once open, `BLKGETSIZE64`, `BLKSSZGET` (logical sector size) and `BLKPBSZGET` (physical) are the ioctls that ask the device; `blkinfo` prints them. This book runs them only on regular files, where `st_blksize` (the file system's preferred I/O size) answers instead.

**`O_DIRECT`** skips the page cache: the kernel hands your memory straight to the device. In return it requires **alignment**: the buffer's address, the file offset and the length must be multiples of the device's logical block size (see `open(2)`, section `O_DIRECT`). `directio` makes one aligned request and three misaligned ones:

<!-- listing: src/directio.zig:25-38 -->
```zig
    const mem = try arena.alignedAlloc(u8, .fromByteUnits(4096), 8192);
    @memset(mem, 0xAB);
    try out.print("aligned write of 4096 bytes at offset 0: ", .{});
    if (sys.pwrite(fd, mem[0..4096], 0)) |n| try out.print("{d} bytes\n", .{n}) else |e| try out.print("{s}\n", .{@errorName(e)});
    try out.print("aligned read of 4096 bytes at offset 0: ", .{});
    @memset(mem, 0);
    if (sys.pread(fd, mem[0..4096], 0)) |n| try out.print("{d} bytes, first byte {x}\n", .{ n, mem[0] }) else |e| try out.print("{s}\n", .{@errorName(e)});
    try out.print("read of 4096 bytes at offset 100 (misaligned offset): ", .{});
    if (sys.pread(fd, mem[0..4096], 100)) |n| try out.print("{d} bytes\n", .{n}) else |e| try out.print("{s}\n", .{@errorName(e)});
    try out.print("read of 100 bytes at offset 0 (misaligned length): ", .{});
    if (sys.pread(fd, mem[0..100], 0)) |n| try out.print("{d} bytes\n", .{n}) else |e| try out.print("{s}\n", .{@errorName(e)});
    try out.print("read of 4096 bytes into a buffer at address+1 (misaligned memory): ", .{});
    if (sys.pread(fd, mem[1..4097], 0)) |n| try out.print("{d} bytes\n", .{n}) else |e| try out.print("{s}\n", .{@errorName(e)});
    return 0;
```

On this machine, with the file on ext4 (`/tmp`) and then on btrfs (the repository), one run each, not checked by the prose test because the answer belongs to the file system:

```console
$ ./zig-out/bin/directio /tmp/dio-test.dat          # ext4
aligned write of 4096 bytes at offset 0: 4096 bytes
aligned read of 4096 bytes at offset 0: 4096 bytes, first byte ab
read of 4096 bytes at offset 100 (misaligned offset): EINVAL
read of 100 bytes at offset 0 (misaligned length): EINVAL
read of 4096 bytes into a buffer at address+1 (misaligned memory): EINVAL
$ ./zig-out/bin/directio out/direct.dat             # btrfs
aligned write of 4096 bytes at offset 0: 4096 bytes
aligned read of 4096 bytes at offset 0: 4096 bytes, first byte ab
read of 4096 bytes at offset 100 (misaligned offset): 3996 bytes
read of 100 bytes at offset 0 (misaligned length): 100 bytes
read of 4096 bytes into a buffer at address+1 (misaligned memory): 4096 bytes
```

Read that twice. On ext4 every misaligned request is refused with `EINVAL`, as the manual says. On btrfs the same requests **succeed**: that file system quietly falls back to buffered I/O (through the page cache) for requests it cannot do directly. (I expected `EINVAL` from both and had written the memory case up as accepted before running it on ext4; the run corrected me.) The manual's rule is what you must obey if you want your program to work everywhere; what one kernel and file system accept is wider and not a promise. This is the habit of the whole book: **the documentation is the contract, the experiment is a data point.**

## 11.9 Damage and the backup

Why does a GPT have two of everything? Because disks fail in small, local ways, and a partition table that is gone is a disk that cannot be used. Flip one bit in the primary entry array and see what the tools say; `flip.py` does it:

<!-- run: cp out/gpt.img out/dmg.img && python3 flip.py out/dmg.img 1064 && ./zig-out/bin/disktool inspect out/dmg.img | sed -n 4,8p -->
```console
$ cp out/gpt.img out/dmg.img && python3 flip.py out/dmg.img 1064 && ./zig-out/bin/disktool inspect out/dmg.img | sed -n 4,8p
flipped bit 0 of byte 1064 (0xff -> 0xfe)
GPT header at LBA 1: revision 10000, header crc ok, disk GUID F5790376-63F2-46B2-89C4-227C625B3877
  usable LBAs 34..65502, 128 entries of 128 bytes at LBA 2, backup header at LBA 65535
  entry array crc BAD
backup header at LBA 65535: crc ok, entry array DIFFERENT FROM the primary
partition table: gpt
```

The array's checksum is reported BAD and the backup copy is no longer identical to the primary: two independent signs. A real tool (`sgdisk`, the firmware) then uses the backup copy and offers to repair the primary. `disktool inspect` only reports; the challenge below makes the reader fall back. Without a boot signature the table is refused outright:

<!-- run[2]: cp out/mbr.img out/nosig.img && printf '\0\0' | dd of=out/nosig.img bs=1 seek=510 conv=notrunc 2>/dev/null && ./zig-out/bin/disktool inspect out/nosig.img -->
```console
$ cp out/mbr.img out/nosig.img && printf '\0\0' | dd of=out/nosig.img bs=1 seek=510 conv=notrunc 2>/dev/null && ./zig-out/bin/disktool inspect out/nosig.img
out/nosig.img: 65536 sectors of 512 bytes
sector 0: no boot signature (bytes 510-511 are 00 00, not 55 aa)
disktool inspect: NoSignature
```

## 11.10 How the tests prove it

`make test` runs `test_ch11.py`, which builds the images with `mkdisk.sh` and then: compares `disktool`'s partition list with `sfdisk -J` for the GPT and the MBR; runs `sfdisk --verify` and `sgdisk -v` on the GPT we wrote; reads partition 1's GUID and name with `sgdisk -i1`; compares the FAT boot-sector fields with `fsck.fat -v`; extracts both partitions and checks them with `fsck.fat` and `tfs fsck`; and inflicts the two damages of section 11.9. It also runs the **control**: it moves a partition's first LBA in a copy of the image and requires the comparison with `sfdisk` to report a difference, so that a comparison that always says "same" cannot pass. Not tested here: real hardware, a drive with 4,096-byte logical sectors (`disktool` assumes 512), and CHS values for disks beyond 8 GiB (`disktool` writes the saturated value only when needed, and nothing reads CHS today).

## 11.11 Guided exercises

Each has a solution in `book_003/exercises/solutions/ch11/` and is re-derived by `check_ch11.py`. Build the chapter first.

1. **Where does partition 2 start, in bytes?** From the `inspect` output, give the byte offset of partition 2 in `out/gpt.img` and its size in sectors; extract it with `dd` and compare it with `disktool extract`.
2. **The protective MBR by hand.** Decode the 16 bytes at offset 446 of `out/gpt.img`: every field, including the CHS ones.
3. **Where is the backup?** Compute from the header's fields where the backup header and the backup array are, and the first and last usable LBA, for this image. Check against both headers.
4. **Why 2048?** Explain why `disktool` and `sgdisk` start partitions on 1 MiB boundaries, and what would happen to a 4 KiB file-system block in a partition starting at sector 63 on a drive with 4 KiB physical sectors.
5. **FAT or not?** Compute the number of data clusters of `out/esp.fat` from its boot sector and decide FAT12, FAT16 or FAT32 by the specification's rule. Then overwrite the label with `FAT32   ` in a copy and see what `fsck.fat` says.
6. **How many requests?** Read the first MiB of `out/gpt.img` with 512-byte requests and then with 128 KiB requests using `blk.Dev`; compare the counts it reports.

## 11.12 Independent challenge: survive a damaged primary

`disktool inspect` reports a damaged primary header but reads nothing from the backup. Write a program that lists the partitions of a GPT image **even when the primary header or its entry array is damaged**, by using the backup at the end of the disk, says which copy it used, and fails with a clear message when both are damaged. Test it on four images: undamaged; a damaged primary header; a damaged primary entry array; both headers damaged.

## 11.13 Documentation exercise

In the kernel documentation for sysfs (`Documentation/ABI/stable/sysfs-block`), find the unit of `/sys/block/<dev>/size`, and the files that give the logical and the physical block size. Verify on every block device of your machine that `size` multiplied by 512 equals the size `lsblk -b` reports, whatever the logical sector size.

## 11.14 Summary

- A block device is an array of sectors addressed by LBA; a block is the file system's unit, a request is the device's. Batching requests is the first optimisation.
- A disk image is a file with the layout of a disk: the same code reads both; only the size is found differently.
- MBR: four 16-byte entries and `55 aa` in sector 0; 32-bit LBAs; CHS fields that are legacy. GPT: header at LBA 1, 128-entry array at LBA 2, CRC-32s, a backup copy at the end, mixed-endian GUIDs, a protective MBR in sector 0.
- A FAT file system's type is decided by the number of data clusters, not by its label.
- A block device node needs permission; `O_DIRECT` needs alignment, and what a kernel accepts beyond the documented rule is not a promise.
- Test a format writer against the system's own tools and against damage, and show the comparison can fail.

**What to carry forward.** `blk.zig` and `part.zig` are the disk layer of Project 3 (the filesystem image tool): a complete image tool is `disktool` plus Chapter 10's `tfs`. In Chapter 16 the firmware reads the same MBR and GPT structures when it starts a machine, and in Chapter 17 you write the boot sector it finds there.
