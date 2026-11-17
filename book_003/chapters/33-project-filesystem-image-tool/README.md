# Chapter 33 — Project 3: A Filesystem Image Tool

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 10](../10-files-and-filesystems/README.md) (files and a file system of our own), [Chapter 11](../11-storage-and-block-devices/README.md) (a device as an array of sectors, MBR and GPT) and [Chapter 31](../31-project-unix-utility-suite/README.md) and [Chapter 32](../32-project-process-supervisor/README.md) for the project pattern: an interface, an acceptance suite that runs any implementation, controls the suite must reject. Book 2's [Chapter 23](../../../book_002/chapters/23-reverse-engineering-binary-file-formats/README.md) is the same skill from the other side: reading a format from its bytes. Chapters 21 to 30 of this book are not required.

**By the end of this project you can:**
- Read an MBR or GPT partition table, and a FAT12, FAT16 or FAT32 file system, from the bytes of a disk image: no mounting, no root, no libraries.
- Decide which FAT it is the way the specifications do, follow a cluster chain through the allocation table, take long names apart, and know what a deleted entry is.
- Build test images of known content with the tools that make and judge file systems (`mkfs.fat`, `fsck.fat`, `sfdisk`, `mke2fs`, `e2fsck`), and use those judges, not your own reader, to say the images are valid.
- Test a reader against a *writer* and against a second reader, written in another language from the same specification.

## 33.1 The brief

Build **`imgtool`** in Zig 0.17.1: a program that inspects a disk image.

```text
imgtool [-p N] parts    IMAGE             the partition table
imgtool [-p N] identify IMAGE             what file system is there
imgtool [-p N] ls       IMAGE [PATH]      a directory
imgtool [-p N] tree     IMAGE [PATH]      a directory and everything below it
imgtool [-p N] cat      IMAGE PATH        a file, to standard output
imgtool [-p N] extract  IMAGE PATH DEST   a file, into DEST
```

`-p N` means "partition N of the table" (a disk image with a partition table); without it the image itself is taken to be the file system. The tool only reads. It is **an educational component**: no writing, no exFAT, no NTFS, no ext4 file reading (ext2/3/4 is *identified*), and no repair of damaged images.

Requirements:

1. **The interface of section 33.2.** Section 33.5's acceptance suite checks it, byte for byte.
2. **Your own code for the formats.** Chapter 11's `blk` and `part` may be used (the reference does); the FAT reader is yours.
3. **Robust against a bad image.** A broken cluster chain, a loop, a table that points outside the disk: an error message and status 1, never a crash and never a hang.
4. **Tests of your own** (unit tests for the parts that need no image) and the acceptance suite, run against your tool.
5. **A design note**, one page: what you read, in what order, what you checked before trusting a number, and one thing you do not handle.

Plan about two weeks of evenings. The reference is `src/imgtool.zig`, 577 lines.

## 33.2 The interface

All output is the plain text below, nothing else. Names are shown as UTF-8; the C locale rules of Chapter 31 do not matter here.

**`parts IMAGE`** prints `scheme: none|mbr|gpt`, then one line per partition, in table order:

```text
scheme: mbr
 1 start=2048 sectors=65536 type=0x0e
```

for MBR (the type byte, two hex digits) and `NN start=S sectors=N type=GUID name=NAME` for GPT (the type GUID in upper case, the name as ASCII). A disk is **`gpt`** when sector 0 is a protective MBR (one entry, type `0xEE`) and sector 1 holds a GPT header (`EFI PART`). It is **`none`** when sector 0 has no `55 AA` signature, or looks like the boot sector of a FAT file system (a valid BPB), or has a boot flag other than `0x00` or `0x80`, or an entry that reaches outside the image: a table that does not make sense is no table. `parts` takes no `-p`.

**`identify IMAGE`** prints `filesystem: KIND` and then:

| Kind | Further lines |
|---|---|
| `FAT12`, `FAT16`, `FAT32` | `label:` (the boot sector's, trailing spaces removed), `bytes per sector:`, `sectors per cluster:`, `reserved sectors:`, `fats:`, `sectors per fat:`, `data clusters:` |
| `ext2/3/4` | `label:`, `block size:`, `blocks:` (from the superblock at byte 1024) |
| `empty` | (the first 4 KiB are all zero) |
| `unknown` | |

and exits 0, except for `empty` and `unknown`, which exit 1. **A FAT's type is decided by the count of data clusters**: below 4085 is FAT12, below 65525 is FAT16, otherwise FAT32. FAT needs 512-byte sectors here. A partitioned disk read without `-p` is `unknown`: its first sector is a table.

**`ls`, `tree`, `cat`, `extract`** work on FAT only. PATH uses `/` and starts at the root (default `/`); components match **without regard to ASCII case**. The name of an entry is its long name if it has a valid one (the long-name entries and their checksum agree with the short entry), else the 8.3 name as stored (`NAME.EXT`, upper case). Deleted entries, the volume label and `.` and `..` are not entries.

- `ls`: one line per entry, sorted by name (bytewise): `T SIZE NAME` with `T` = `d` or `-` and `SIZE` right-aligned in 10 columns (directories: 0).
- `tree`: the directory's name and `/` (the root: `/`), then every entry indented by two spaces per level, directories followed by `/`, each level sorted.
- `cat`: the bytes of the file. `extract`: the same, into DEST (created or truncated), nothing on standard output.

**Errors** go to standard error as `imgtool: MESSAGE` and exit 1; the messages are `IMAGE: No such file or directory`, `IMAGE: no partition N`, `IMAGE: not a FAT file system`, `PATH: no such file or directory`, `PATH: not a directory` (ls and tree of a file), `PATH: is a directory` (cat and extract of a directory) and, for a cluster chain that does not hold together, `IMAGE: the file system is damaged (a cluster chain is broken)`. A usage error (an unknown command, the wrong number of operands, `-p` without a number) prints a usage line and exits 2.

## 33.3 Design milestones

| # | Milestone | You know it is done when |
|---|---|---|
| M1 | Open an image as sectors; `parts` for MBR | the `parts` cases of `mbr.img` pass |
| M2 | GPT, and "no table" | all seven `parts` cases pass |
| M3 | Read a FAT boot sector; `identify` | the `identify` cases pass for all three FATs |
| M4 | A directory of 8.3 names; `ls`; the FAT (all three entry widths) | the FAT16 `ls` cases pass |
| M5 | Long names; directories of several clusters; `tree` | the `ls` and `tree` cases of all images pass |
| M6 | Files through the cluster chain; `cat`, `extract`; every error | all cases pass, including the fragmented file |
| M7 | The design note | one page, written last |

```text
   disk image
   ┌────────┬───────────────────────────┬────────────────────────┬──── ...
   │ sector │ partition 1               │ partition 2            │
   │ 0: MBR │ (a file system starts     │                        │
   │        │  at its first sector)     │                        │
   └────────┴───────────────────────────┴────────────────────────┴──── ...
   -p 1 means: add start LBA x 512 to every offset, and stop at 'sectors' x 512
```

## 33.4 The fixtures: images of known content

A tool that reads disk images has to be tested on disk images, and "known content" means *someone else* put the files there. `fixtures.py` builds seven images, the same bytes every time, from a description of what each must hold (`TREES`, in `fixtures.py`): the **truth** the acceptance tests use. Nothing is ever read from an image to compute an expectation.

| Image | What it is | Why it is in the set |
|---|---|---|
| `fat12.img` | a 1.44 MB floppy, 1 sector per cluster | 12-bit table entries, packed three bytes to two |
| `fat16.img` | 32 MiB, 4 sectors per cluster | the usual case; its 65,536 sectors do not fit the 16-bit total (Exercise 1) |
| `fat32.img` | 40 MiB, 1 sector per cluster | the root directory is a chain; a directory of 60 files over several clusters; a 150,000-byte file in scattered clusters |
| `mbr.img` | an MBR disk: FAT16 (type `0x0e`) and ext2 (type `0x83`) | `-p`, `parts`, a table that is not at offset 0 of a file system |
| `gpt.img` | a GPT disk: FAT32 (named `DATA`) and ext2 (`linux root`) | GPT, a protective MBR, named partitions |
| `blank.img`, `noise.img` | 1 MiB of zeros; 64 KiB of noise | `empty` and `unknown`, and a "table" that is really noise |

Every FAT tree holds the same awkward names: `Long File Name.txt` (a long name, 3 clusters, stored in scattered clusters), `readme.md` (lower case: needs a long name), `UPPER.TXT` (a short name), `a.b.c.txt` (dots in the name), `no_ext`, `café crème.txt` (not ASCII: UTF-16 on disk), an empty file (no cluster at all), a directory two levels down, and a file whose entries are marked deleted.

The images are not made by the tool under test or by any reader. They are made by the programs that make file systems, and **the judges are the programs that check them**:

- `mkfs.fat` makes the empty FAT12/16/32 file systems and `fatput.py` (a populator written for this chapter) puts the files in: long-name entries with their checksum, aliases with `~1` tails, directories that grow, files in every second free cluster, a deleted entry, the FSInfo sector of FAT32. **`fsck.fat -n` must say the result is a valid file system** (`check_ch33.py` runs it on every image and on both partitions).
- `sfdisk` writes the MBR and GPT tables; **`sfdisk -J` must agree** with the table the tests expect.
- `mke2fs` makes the ext2 partitions; `e2fsck -fn` must find nothing wrong.

```text
   fixtures.py ─> mkfs.fat / mke2fs / sfdisk ─> empty file systems, tables
        │                                          │
        └── the TRUTH (TREES) ─> fatput.py ────────┘  puts the files in
                 │                      │
                 │                      v
                 │              out/images/*.img  <── fsck.fat -n, e2fsck -fn, sfdisk -J: judges
                 v
            model.py ─> what every command must print ─> accept.py compares with the tool under test
```

## 33.5 The acceptance tests

`accept.py` runs your tool on the images and compares its standard output byte for byte, its standard error and its exit status with what `model.py` says, and for `extract` the bytes of the file it wrote. It does not know your language.

<!-- run: python3 accept.py --list -->
```text
$ python3 accept.py --list
154 cases
```

<!-- expect: python3 accept.py --list => 154 cases -->

There are 154 cases. Run them against your tool with `make accept TOOL=/path/to/imgtool`; the images are built the first time.

<!-- run: python3 accept.py -q -->
```text
$ python3 accept.py -q
154 of 154 cases pass
```

### Three implementations and two controls

1. **The reference**, `zig-out/bin/imgtool`.
2. **`alt/imgtool`**, a second implementation in Python (standard library only), written from section 33.2. The cases do not care which language the tool is in, and two readers written separately that agree on 154 cases make a misreading of the specification less likely than one.

<!-- run: python3 accept.py --tool alt/imgtool -q -->
```text
$ python3 accept.py --tool alt/imgtool -q
154 of 154 cases pass
```

3. **Two controls**, builds of the reference with one classic mistake put back: `imgtool-contiguous` reads a file as if its clusters were consecutive, `imgtool-deleted` lists deleted entries.

<!-- expect: python3 accept.py --tool zig-out/bin/imgtool-contiguous -q | tail -1 => 141 of 154 cases pass -->

<!-- expect: python3 accept.py --tool zig-out/bin/imgtool-deleted -q | tail -1 => 139 of 154 cases pass -->

The first control passes **141 of 154 cases pass** and fails the 13 that read a file longer than one cluster on the FAT12 and FAT32 images; it passes every case on the FAT16 images, where a cluster is 2 KiB and a 1,500-byte file never needs a second one. The second control passes 139 of 154: it fails the 15 cases that list `/docs`, the directory that holds the deleted file, or a tree that contains it. Both are caught; the failures are where the specification says they must be. The second control passes **139 of 154 cases pass**, and every one of its 15 failures is a listing of `/docs`.

## 33.6 The reference implementation

`src/imgtool.zig`, 577 lines. Five things in it are worth reading.

```text
   one FAT volume (sizes are in sectors; the numbers of fat16.img)
   ┌──────────┬─────────┬─────────┬──────────────────┬───────────────────────────────────────┐
   │ boot     │ reserved│  FAT 1  │  FAT 2 (a copy)  │ root dir (FAT12/16 only: fixed area)  │
   │ sector 0 │ (4 in all)  64    │       64         │  512 entries = 32 sectors             │
   └──────────┴─────────┴─────────┴──────────────────┴───────────────────────────────────────┘
   then the data area: cluster 2, cluster 3, ... (the first two FAT entries are reserved)
   a FAT32 root directory is not an area: it is an ordinary chain that starts at 'root cluster'
```

**1. Is this a partition table at all?** An MBR and a FAT boot sector both end with `55 AA`, and the bytes 446 to 509 of a boot sector are boot code that can look like partition entries. The reference asks first whether sector 0 is a FAT boot sector, then checks each flag byte and each entry's range:

<!-- listing: src/imgtool.zig:77-110 -->
```zig
fn readTable(dev: *blk.Dev) !Table {
    var t: Table = .{ .scheme = .none, .parts = .empty };
    var s0: [512]u8 = undefined;
    try dev.read(0, &s0);
    if (looksLikeFatBoot(&s0)) return t;
    var mp: [4]part.Part = undefined;
    const n = part.parseMbr(&s0, &mp) catch return t;
    for (0..4) |i| { // a real MBR has 0x00 or 0x80 in each flag byte; boot code and BPB fields rarely do
        const flag = s0[446 + 16 * i];
        if (flag != 0 and flag != 0x80) return t;
    }
    for (mp[0..n]) |p| {
        if (p.first == 0 or p.sectors == 0 or p.first + p.sectors > dev.sectors) return t;
    }
    t.scheme = .mbr;
    if (n == 1 and mp[0].mbr_type == 0xee) { // a protective MBR: look for the real table
        var s1: [512]u8 = undefined;
        try dev.read(1, &s1);
        if (part.parseGptHeader(&s1)) |h| {
            if (h.entry_size == part.gpt_entry_size and h.num_entries <= 1024) {
                const bytes = h.num_entries * h.entry_size;
                const array = try gpa.alloc(u8, (bytes + 511) / 512 * 512);
                try dev.read(h.entries_lba, array);
                t.scheme = .gpt;
                for (0..h.num_entries) |slot| {
                    if (part.getGptEntry(array, slot)) |p| try t.parts.append(gpa, p);
                }
                return t;
            }
        }
    }
    for (mp[0..n]) |p| try t.parts.append(gpa, p);
    return t;
}
```

```text
   sector 0:  no 55 AA, or a FAT boot sector, or a bad flag byte, or an entry past the disk ─> none
      │
      ├─ one entry of type 0xEE, and "EFI PART" in sector 1 ─> gpt (entries at the header's LBA)
      └─ otherwise ───────────────────────────────────────> mbr (up to four entries at offset 446)
```

**2. The FAT type from the count.** `Fat.open` computes the number of data clusters from the boot sector's fields (total sectors from the 16-bit field, or from the 32-bit one when the 16-bit one is 0; FAT size likewise; the root directory area; the sectors per cluster) and applies the thresholds. The 12-bit entries are the only part with any arithmetic in it:

<!-- listing: src/imgtool.zig:189-220 -->
```zig
    fn entry(f: *const Fat, c: u32) u32 {
        return switch (f.kind) {
            12 => blk12: {
                const o = c * 3 / 2;
                const v = std.mem.readInt(u16, f.table[o..][0..2], .little);
                break :blk12 if (c & 1 == 1) v >> 4 else v & 0xfff;
            },
            16 => std.mem.readInt(u16, f.table[c * 2 ..][0..2], .little),
            else => std.mem.readInt(u32, f.table[c * 4 ..][0..4], .little) & 0x0fff_ffff,
        };
    }

    fn isEnd(f: *const Fat, v: u32) bool {
        return switch (f.kind) {
            12 => v >= 0xff8,
            16 => v >= 0xfff8,
            else => v >= 0x0fff_fff8,
        };
    }

    fn clusterOffset(f: *const Fat, c: u32) u64 {
        return f.data_start + @as(u64, c - 2) * f.csize();
    }

    /// The next cluster of a chain, or null at its end. A bad pointer (free, reserved, bad, out of range) is an error.
    fn next(f: *const Fat, c: u32) !?u32 {
        const v = f.entry(c);
        if (f.isEnd(v)) return null;
        if (v < 2 or v >= f.clusters + 2) return error.CorruptChain;
        return v;
    }
```

**3. A chain is a linked list you must not trust.** `next` returns the next cluster, or null at the end marker, or `error.CorruptChain` for a pointer that is free, reserved, bad or outside the volume; `stream` also counts the clusters it has followed, so a loop ends in an error instead of a hang.

```text
   directory entry: BIG~1.BIN  size 150000  first cluster 25
        │
        v    the FAT: entry n holds the number of the cluster that follows n
   FAT[25] = 27 ─> FAT[27] = 29 ─> FAT[29] = 31 ─> ... ─> FAT[last] = end marker (>= 0x0FFFFFF8)
   data:  cluster 25   cluster 27   cluster 29                  (293 clusters, 512 bytes each)
   a reader that adds 1 instead of looking in the FAT reads clusters 25, 26, 27...: the control
```

**4. A directory is a list of 32-byte slots.** `listDir` reads a directory's bytes (a chain, or the fixed root area of FAT12/16) and walks them: `0x00` ends the directory, `0xE5` marks a deleted entry, attribute `0x0F` is a long-name entry that belongs to the short entry that follows. A long name counts only if its pieces come in order, their checksums agree, and the checksum equals the one computed from the short entry:

<!-- listing: src/imgtool.zig:248-252 -->
```zig
fn lfnChecksum(short: *const [11]u8) u8 {
    var s: u8 = 0;
    for (short) |c| s = ((s >> 1) | ((s & 1) << 7)) +% c;
    return s;
}
```

```text
   ┌ slot 0   0x42 'e.txt' ....   attr 0x0F  checksum 212    long-name entry: LAST piece first
   │ slot 1   0x01 'Long File Na'  attr 0x0F  checksum 212    long-name entry 1 (13 units each)
   └ slot 2   'LONGFI~1TXT'  attr 0x20  cluster 5  size 1500   the short entry: checksum 212
   0x00 as the first byte: no more entries.   0xE5 as the first byte: this entry was deleted.
```

**5. Path lookup is a loop of directory listings.** Each component is looked up in the listing of the previous one, ignoring ASCII case:

<!-- listing: src/imgtool.zig:384-403 -->
```zig
fn resolve(f: *const Fat, path: []const u8) !?Found {
    var cur: Found = .root;
    var it = std.mem.tokenizeScalar(u8, path, '/');
    while (it.next()) |comp| {
        const dir: Dir = switch (cur) {
            .root => .root,
            .entry => |e| if (e.is_dir) .{ .cluster = e.cluster } else return null,
        };
        const list = try listDir(f, dir);
        var hit: ?Entry = null;
        for (list) |e| {
            if (std.ascii.eqlIgnoreCase(e.name, comp)) {
                hit = e;
                break;
            }
        }
        cur = .{ .entry = hit orelse return null };
    }
    return cur;
}
```

The reference reads the whole FAT into memory (the largest here, the FAT32 volume's, is about 320 KiB) and a directory at a time; a file is copied cluster by cluster, never whole.

## 33.7 What the tests found (and what I got wrong)

- **The writer was wrong before the reader was.** The first `fatput.py` produced images that `fsck.fat` accepted and that every reader read correctly, and still had a bug: its 8.3 alias generator dropped every character (the alias of `docs` was `~1`, not `DOCS~1`), because a set of byte values was tested with characters. Nothing noticed: the image was valid, and the bug was invisible because every reader preferred the long name. Exercise 3 found it: I had written the exercise to look for `DOCS~1` and the entry was not there.
- **`fsck.fat -n` found an orphan.** My deleted file's clusters were still marked allocated in the FAT, though no entry led to them: "Reclaimed 1 unused cluster". A real deletion frees the clusters. That is why the fixture's deleted file has no chain: a reader that follows the FAT to find it cannot, and Exercise 4 reads the data directly.
- **FAT16 with 65,536 sectors has a total of 0.** The 16-bit total-sectors field cannot hold 65,536, so `mkfs.fat` leaves it 0 and puts the count in the 32-bit field. My first Exercise 1 script printed `total sectors 0` and a cluster count of -41. The reference had the fallback; the exercise did not.
- **Two things I got wrong about the tools.** `mkfs.fat -C` refuses to overwrite a file (a second build failed until the fixture builder removed the old image first), and a `fsck.fat -v` that I ran without `-n` did not return. Every judge in this chapter runs with `-n`.
- **Not tested, and said so:** exFAT, NTFS, files over 4 GiB, sectors of 4096 bytes, a corrupted FAT (the chain error is one unit test and one hand-made case, not a fuzz run), a table whose backup copy differs (GPT has a second header at the end of the disk: the reference trusts the first), and UTF-16 outside the Basic Multilingual Plane (the code handles it and a unit test pins it, but no image holds such a name).

## 33.8 Test plan and rubric

| Layer | What it checks | Where |
|---|---|---|
| Unit | the 12-bit entry, the checksum, UTF-16 | `zig build test` |
| Acceptance | the interface on seven images, byte for byte | `accept.py` |
| Second implementation | that the specification, not one program, is what is tested | `alt/imgtool` |
| Controls | that the suite can fail, and where | the two `imgtool-*` builds |
| Fixture judges | that the images are valid | `fsck.fat`, `sfdisk`, `e2fsck` in `check_ch33.py` |

| Criterion | Points | Full marks |
|---|---|---|
| Acceptance: all 154 cases | 40 | 154 of 154 |
| Robustness: a damaged image gives an error, not a crash or a hang | 15 | your own damaged images (a loop, a pointer past the end, a truncated file) |
| Partition tables (MBR, GPT, none) | 10 | the seven `parts` cases and `-p` on both disks |
| Long names and big directories | 10 | `ls /many`, every long-name case |
| Unit tests | 10 | the arithmetic and the decoding, without an image |
| Design note | 10 | what you read, what you checked before trusting it, one thing not handled |
| Honesty | 5 | a list of what it does not do |

## 33.9 Guided exercises

Each is a question about the fixtures, answered with a script that reads the raw bytes (the standard library's `struct` is all you need).

1. **Which FAT?** Decode the boot sector of `fat16.img` by hand and decide, from the fields, whether it is FAT12, 16 or 32. Check against `fsck.fat -n -v` and `imgtool identify`. What does the type string at offset 54 have to do with the decision?
2. **A chain through the FAT.** Follow the cluster chain of `/big.bin` on `fat32.img` through the allocation table. How many clusters, how many fragments, and does a file read from the chain equal the file?
3. **A long name on disk.** Take apart the directory entries of `Long File Name.txt` in `/docs` of `fat16.img`: how many long-name entries, in what order, which short alias, and does the stored checksum match?
4. **The deleted file.** Find the deleted entry in `/docs` of `fat16.img`. What is left of its name? Get its content back, and say what would be different on a real disk.

## 33.10 Independent challenge: `imgtool stat`

Add **`stat IMAGE PATH`**: `type: file|directory`, `size:`, `first cluster:`, `clusters:` (the length of the chain) and `fragments:` (the number of runs of consecutive clusters), one per line. A file with no cluster has first cluster 0; the FAT12/16 root directory has no clusters at all. Write the acceptance cases first, from what the fixture builder recorded about the clusters it allocated (`manifest.json` has them), so that the numbers come from the *writer*, then add the command, then show that the unchanged reference fails every new case and that all 154 old ones still pass.

## 33.11 Documentation exercise

UEFI 2.11, section 13.3.1.2 (File Names), says things about 8.3 names, long names and case that a FAT reader must get right. Find the three sentences, and show each of them on `fat16.img` with a few lines of script. Then find out what the same document says about **how a FAT decides between FAT12, FAT16 and FAT32**, and what the real source of that rule is.

## 33.12 Summary and what to carry forward

- A format is what its bytes say, and a reader earns trust by being tested on images that someone else made and someone else checked. Both halves matter: the fixture builder had a bug nobody saw, and `fsck.fat` found another.
- Everything a reader believes must be checked before it is followed: a table that points outside the disk, a chain that points at a free cluster, a long name whose checksum disagrees. The failure mode of a file-system reader is not a wrong answer; it is believing a number.
- Two implementations of one specification, and controls that fail on purpose, are cheap and find most misreadings.
- Carry forward: the three project chapters share a shape (an interface, a suite that runs any implementation, a second implementation or controls, and solutions that are verified by a checker). The capstone chapters that follow in this book build on it.
