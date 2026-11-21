# Chapter 10 — Files and Filesystems

<!-- diagrams: 6 -->

**Prerequisites:** [Book 1, Chapter 21](../../../book_001/chapters/21-files/README.md) (files from assembly: `open`, `read`, `write`, `close`), [Book 1, Chapter 15](../../../book_001/chapters/15-data-structures/README.md) (arrays and records laid out in memory) and [Book 2, Chapter 15](../../../book_002/chapters/15-elf-internals/README.md) (a binary format read with a parser you wrote). From this book: nothing yet beyond the language basics of Chapters 3 and 4 (Zig 0.17.1, `zig build`); the system-call layer this chapter uses, `src/sys.zig`, is explained here.

**By the end of this chapter you can:**
- Say what a file descriptor is, what an open file description is, and what an inode is, and show with a program that they are three different things.
- Read the metadata of any file with `statx(2)`, explain the permission bits and the special bits, and say which class (owner, group, other) decides.
- List a directory with `getdents64(2)`, walk a tree without being fooled by a link that points back up it, and say why a directory's size means nothing.
- Read the mount table, tell a stored file system from a virtual one, and explain why `/proc/self/status` has size 0 and still has contents.
- Design a small file system on paper (superblock, bitmaps, inodes, directories), write it in Zig, and prove it right with a model, a second reader, damage tests and a consistency checker.

A file system is the operating system's answer to one question: *how do named, growing, shareable pieces of data live on a device that only knows how to read and write numbered blocks?* This chapter takes it from both sides. First the **interface** that every Linux program uses (descriptors, `statx`, directories, mounts), by writing the small utilities you have used all your life: `ls`, a tree walker, `du`, a mount lister. Then the **inside**, by building one: TFS1, a file system of our own design that lives in an ordinary file, with a tool that creates it, fills it, empties it and checks it. Chapter 11 puts it inside a partitioned disk image; Project 3 (the filesystem image tool) builds on it.

**A rule for this chapter.** Everything runs without privileges and without mounting anything. TFS1 lives in a file you own; the tools only read and write that file. Nothing here touches a real disk.

## 10.1 The small layer that talks to the kernel

Zig's standard library has a rich file API, and in Zig 0.17.1 it is organised around `std.Io`. This book starts one level lower, on purpose: a systems programmer should be able to say which system call a line of code makes. Zig exposes the raw calls in `std.os.linux`: each function takes the arguments of the system call and returns a `usize`, the value the kernel returned, where an error is a small negative number in disguise (the kernel returns `-errno`).

`src/sys.zig` wraps those calls so that each is still exactly one call, but an error becomes a Zig error named after the errno (`error.ENOENT`, `error.EACCES`, ...):

<!-- listing: src/sys.zig:11-25 -->
```zig
pub const Known = error{
    EPERM, ENOENT, EIO, ENXIO, EBADF, EAGAIN, ENOMEM, EACCES, EFAULT, EBUSY, EEXIST, EXDEV, ENODEV, ENOTDIR,
    EISDIR, EINVAL, ENFILE, EMFILE, ENOTTY, EFBIG, ENOSPC, ESPIPE, EROFS, ENAMETOOLONG, ENOTEMPTY, ELOOP,
    ENOSYS, EOVERFLOW, ERANGE,
};
pub const Error = Known || error{Unexpected};

/// Turn the kernel's return value into a result or an error (the kernel returns -errno in -4095..-1).
pub fn check(rc: usize) Error!usize {
    const e = linux.errno(rc);
    if (e == .SUCCESS) return rc;
    inline for (@typeInfo(Known).error_set.error_names.?) |name| {
        if (e == @field(linux.E, name[1..])) return @field(Known, name);
    }
    return error.Unexpected;
```

There is nothing hidden here. The kernel reports failure as a value between -4095 and -1; `linux.errno` turns that into an enum, and the loop turns the enum into the matching Zig error. Every other function of `sys.zig` is one line: `open` is `openat(AT_FDCWD, ...)`, `read` is `read`, and so on.

> **Zig 0.17.1.** Three facts from writing this layer, all checked against the compiler: the build is `zig build` with `b.createModule` and `b.addExecutable(.{ .root_module = ... })`; a program's `main` may take a `std.process.Init` (with the allocator, the arguments and the `Io` in it); and array repetition with `**` is gone: write `@splat(0)`. The standard library's source is in `~/.zvm/0.17.1/lib/std`: read it, do not trust memory (including this book's).

## 10.2 File descriptors

A **file descriptor** is a small integer, an index into a per-process table. The entry it selects points to an **open file description**, a kernel object that holds the file offset, the flags (`O_APPEND`, ...) and a pointer to the file itself, the **inode**. Two descriptors can point to the same description (that is what `dup` does), and two descriptions can point to the same inode (that is what opening a file twice does).

```text
 process A's descriptor table          kernel: open file descriptions         kernel: inodes
 +-----+-------------------+           +-------------------------+          +--------------+
 |  3  |  ---------------------------> | offset 2   O_RDONLY     | -------> | inode 4711   |
 +-----+-------------------+     +---> | (opened as `a`)         |    +---> | size, mode,  |
 |  4  |  ---------------------------> | offset 4   O_RDONLY     | ---+     | blocks ...   |
 +-----+-------------------+     |     | (opened as `b`)         |          +--------------+
 |  5  |  (dup of 3) --------------+   +-------------------------+
 +-----+-------------------+
```

`fdtour` runs seven small experiments, each of which turns a sentence of the manual into something you can see:

<!-- listing: src/fdtour.zig:27-46 -->
```zig
    // 1. Two opens, two offsets; a dup, one offset.
    {
        try say("1. descriptors and offsets\n", .{});
        const fd0 = try sys.open(file, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true }, 0o666);
        defer sys.close(fd0);
        try sys.writeAll(fd0, "0123456789");
        const a = try sys.open(file, .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(a);
        const b = try sys.open(file, .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(b);
        const c = try sys.dup(a);
        defer sys.close(c);
        var two: [2]u8 = undefined;
        _ = try sys.read(a, &two);
        _ = try sys.read(b, &two);
        _ = try sys.read(b, &two);
        try say("   a read 2 bytes; b read 4 bytes; offsets now: a={d} b={d} c(dup of a)={d}\n", .{
            try sys.lseek(a, 0, 1), try sys.lseek(b, 0, 1), try sys.lseek(c, 0, 1),
        });
    }
```

<!-- run: ./zig-out/bin/fdtour out/fdtour.d -->
```console
$ ./zig-out/bin/fdtour out/fdtour.d
1. descriptors and offsets
   a read 2 bytes; b read 4 bytes; offsets now: a=2 b=4 c(dup of a)=2
2. O_APPEND
   seek to 0, write 2 bytes: the file is 12 bytes long and the offset is 12
3. mode and umask
   open(O_CREAT, 0666) with umask 022 gives mode 644
   the same open again with O_EXCL fails: EEXIST
4. unlink while open
   after unlink: nlink=0, read back "still here"; the name is gone: ENOENT
   /proc/self/fd/N ends with " (deleted)"
5. a sparse file
   size 1048576 bytes; 512-byte blocks allocated: far fewer than 2048
6. a virtual file
   /proc/self/status: st_size = 0, bytes read = more than 100
7. a directory descriptor
   created "inside" through the old descriptor after the rename; it is in d2: yes
```

Read the first two experiments against the diagram. `a` read two bytes, so *its* description's offset is 2; `b` is a different description and has read four; `c`, the `dup` of `a`, reports 2 because it *is* `a`'s description. That is why a program that `fork`s and shares a descriptor with its child shares the position too.

The other five are the facts you meet most often:

- **O_APPEND** makes every write go to the current end of the file, whatever the offset says (experiment 2: after seeking to 0 and writing two bytes the file is 12 bytes long, not 10).
- **The mode you pass is not the mode you get.** The process's `umask` clears bits: `0666 & ~022 = 0644` (experiment 3). The program sets the umask itself so that the output does not depend on the shell that started it. `O_EXCL` with `O_CREAT` is how you create a file and learn atomically that you are the one who created it: the second attempt fails with `EEXIST`.
- **A name is not the file** (experiment 4). `unlink` removes the *name*; the file lives while a descriptor is open, and `/proc/self/fd/N` shows a link whose target ends in ` (deleted)`. This is how a program can open a temporary file and make sure it disappears however the program ends.
- **A file can be mostly nothing** (experiment 5). The file was made 1,048,576 bytes long and has one byte written at the end; `st_blocks` is a tiny fraction of the 2,048 blocks a full copy would need, because the file system never stored the hole. Size and allocation are different numbers.
- **Some files have no size** (experiment 6): `/proc/self/status` says `st_size = 0` and returns bytes. The kernel makes the text when you read; there is no stored length. Never trust `st_size` to size a buffer for a file under `/proc` or `/sys`; `sys.readFileAlloc` reads until `read` returns 0.
- **A directory descriptor is a handle on a directory, not on a path** (experiment 7): after the directory is renamed, `openat` through the old descriptor still creates the file *in that directory*. This is why `openat` and friends exist: they avoid races between checking a path and using it.

## 10.3 Metadata: `statx` and the permission bits

`statx(2)` returns everything the kernel knows about a file: type, mode, owner, link count, size, blocks, times. Its argument is a mask saying which fields the caller wants (a file system may not know all of them), and the answer says which fields it filled in. `sys.statx` asks for the basic set and, with `follow = false`, does not follow a final symbolic link (what `lstat` did).

The mode is one 16-bit number with three parts:

```text
 bit  15 14 13 12 | 11  10  9 | 8 7 6 | 5 4 3 | 2 1 0
      +-----------+-----------+-------+-------+------+
      |   type    | suid sgid | owner | group |other |
      |           |      sticky| r w x | r w x | r w x|
      +-----------+-----------+-------+-------+------+
 type: 1000 regular  0100 directory  1010 symbolic link  0010 character device  0110 block device ...
```

`zls` prints it the way `ls -l` does. The tree the chapter explores is built by `mkfixture.sh` with explicit modes, so the output is the same everywhere:

<!-- run: ./zig-out/bin/zls -l out/tree -->
```console
$ ./zig-out/bin/zls -l out/tree
-rw-r--r--  2      12 README
-rw-r--r--  2      12 README.hard
lrwxrwxrwx  -       - dangling -> nowhere
lrwxrwxrwx  -       - link -> README
drwxr-xr-x  -       - notes
-rwxr-xr-x  1      10 run.sh
-rw-------  1       2 secret
drwxrwxrwt  -       - sticky
```

Look at what the output teaches. `README` and `README.hard` have link count 2: they are two names for one inode (`ln` made the second). `link` and `dangling` are symbolic links: a small file whose contents are a path, followed when you open it; `dangling` points to nothing and is still a perfectly good link. `secret` is `rw-------`; `run.sh` has `x` bits; `sticky` is `drwxrwxrwt`, where the final `t` is the sticky bit (in a sticky directory only the file's owner, the directory's owner or root may delete or rename a file: that is how `/tmp` works). Directory sizes and directory link counts are printed as `-` because they mean different things on different file systems: ext4 reports a multiple of the block size, btrfs reports a number derived from the names, tmpfs something else again.

**Which class decides?** The kernel checks the process's user ID against the file's owner; if they match, *only the owner bits* are consulted. Otherwise, if the file's group is the process's group or one of its supplementary groups, the group bits decide; otherwise the other bits. So a file `-r--rw-rw-` is not writable by its owner, though everyone else can write it. (Root bypasses the check. ACLs and capabilities add more rules: Chapter 12 builds a tool that shows where the simple rule and the kernel disagree.)

## 10.4 Directories

A directory is a file whose contents are a list of (name, inode number) pairs. `getdents64(2)` returns them in a buffer of variable-length records, in an order the file system chooses, so `zls` sorts them. `sys.DirIter` walks the buffer:

<!-- listing: src/sys.zig:141-163 -->
```zig
pub const DirIter = struct {
    fd: Fd,
    buf: [8192]u8 align(8) = undefined,
    pos: usize = 0,
    end: usize = 0,

    pub fn next(it: *DirIter) Error!?DirEntry {
        while (true) {
            if (it.pos >= it.end) {
                const n = try check(linux.getdents64(it.fd, &it.buf, it.buf.len));
                if (n == 0) return null;
                it.pos = 0;
                it.end = n;
            }
            const rec: *align(1) const linux.dirent64 = @ptrCast(&it.buf[it.pos]);
            it.pos += rec.reclen;
            const name_ptr: [*:0]const u8 = @ptrCast(&it.buf[it.pos - rec.reclen + @offsetOf(linux.dirent64, "name")]);
            const name = std.mem.span(name_ptr);
            if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) continue;
            return .{ .ino = rec.ino, .kind = rec.type, .name = name };
        }
    }
};
```

Two things in that code are worth remembering. The record carries the inode number and a type byte (`d_type`), but the type byte may be `DT_UNKNOWN` on a file system that does not fill it in, so a portable program calls `statx` when it needs the type: `zls` and `zwalk` call it anyway. And `.` and `..` are returned by the kernel but are not *names in the tree*, so the iterator skips them.

## 10.5 Walking a tree

`zwalk` prints the tree by recursion: for each name, `statx` it *without following links*, and descend into directories.

<!-- run: ./zig-out/bin/zwalk out/tree -->
```console
$ ./zig-out/bin/zwalk out/tree
out/tree/
  .hidden
  README
  README.hard
  dangling -> nowhere
  link -> README
  notes/
    a.txt
    b.txt
    up -> ..
  run.sh
  secret
  sticky/
2 directories, 7 files, 3 symbolic links, 0 cycles
```

A walker that follows symbolic links can be sent in circles: `notes/up` points to `..`, so `notes/up/notes/up/...` never ends. `zwalk --follow` follows links and remembers the (device, inode) of every directory on the path it is currently walking; if the next directory is on that path it reports a cycle instead of entering:

<!-- listing: src/zwalk.zig:52-64 -->
```zig
    fn enter(self: *Walker, path: [:0]const u8, st: sys.Stat, depth: usize, via_link: bool) anyerror!void {
        const id: Id = .{ .dev_major = st.dev_major, .dev_minor = st.dev_minor, .ino = st.ino };
        for (self.path_ids.items) |seen| {
            if (std.meta.eql(seen, id)) {
                self.cycles += 1;
                try self.out.print("{s}[cycle: {s} is a directory already being walked]\n", .{ indent(depth), path });
                return;
            }
        }
        _ = via_link;
        try self.path_ids.append(self.arena, id);
        defer _ = self.path_ids.pop();
        try self.walk(path, depth);
```

<!-- run: ./zig-out/bin/zwalk --follow out/tree -->
```console
$ ./zig-out/bin/zwalk --follow out/tree
out/tree/
  .hidden
  README
  README.hard
  dangling -> nowhere
  link -> README
  notes/
    a.txt
    b.txt
    up -> ..
      [cycle: out/tree/notes/up is a directory already being walked]
  run.sh
  secret
  sticky/
2 directories, 7 files, 3 symbolic links, 1 cycles
```

```text
   out/tree/                  path_ids = [ tree ]
   +-- notes/                 path_ids = [ tree, notes ]
       +-- up -> ..           target is `tree`, already in path_ids
                              => report the cycle, do not enter
```

Why the (device, inode) pair and not the path? Because the same directory has many paths (`out/tree/notes/up` and `out/tree` are one directory) but one identity, and because an inode number is only unique inside one file system, so the device number is part of the identity.

## 10.6 Mounting and virtual file systems

A Linux system has one tree of names, built from several file systems by **mounting**: attaching the root of one file system to a directory of another. The kernel's list of what is mounted where is `/proc/self/mountinfo`, one line per mount; its format is in `proc_pid_mountinfo(5)`: a mount ID, the parent's ID, the device number, the root within the file system, the mount point, the options, optional fields up to a lone `-`, then the file-system type, the source and the super-block options. `mounts` parses it:

<!-- listing: src/mounts.zig:10-21 -->
```zig
pub fn parseLine(line: []const u8) ?Mount {
    var it = std.mem.tokenizeScalar(u8, line, ' ');
    const id = it.next() orelse return null;
    const parent = it.next() orelse return null;
    const dev = it.next() orelse return null;
    const root = it.next() orelse return null;
    const point = it.next() orelse return null;
    const opts = it.next() orelse return null;
    while (it.next()) |f| if (std.mem.eql(u8, f, "-")) break else {}; // skip the optional fields
    const fstype = it.next() orelse return null;
    const source = it.next() orelse return null;
    return .{ .id = id, .parent = parent, .dev = dev, .root = root, .point = point, .opts = opts, .fstype = fstype, .source = source };
```

The `-` separator is the trick: the optional fields (`shared:13`, `master:1`) come before it and have no fixed count, so the parser reads fields until it meets a lone `-`. Run on a sample file (ten lines in the real format, in `samples/mountinfo`; `mounts` with no argument reads the live table):

<!-- run: ./zig-out/bin/mounts samples/mountinfo -->
```console
$ ./zig-out/bin/mounts samples/mountinfo
virtual   proc     /proc
virtual   sysfs    /sys
virtual   devtmpfs /dev
virtual   devpts   /dev/pts
virtual   tmpfs    /run
stored    ext4     /
virtual   cgroup2  /sys/fs/cgroup
stored    vfat     /boot/efi
stored    btrfs    /data
stored    btrfs    /data/snap
4 stored, 6 virtual
```

`proc`, `sysfs`, `tmpfs`, `devtmpfs`, `devpts`, `cgroup2` are **virtual file systems**: there is no device behind them. They are kernel data structures that present themselves as files, so that the interface of files (`open`, `read`, `readdir`) can carry information about processes (`/proc`), devices (`/sys`), terminals (`/dev/pts`) and control groups. `ext4`, `vfat`, `btrfs` store their files on a block device. The last line of the sample is a **bind-like second mount of the same btrfs device** (a subvolume mounted again): one file system can appear at more than one place. This is exactly why `zwalk` and the du exercise below identify files by (device, inode) rather than by path.

## 10.7 Designing a file system: TFS1

Enough interface. What would it take to *be* a file system? TFS1 is the smallest design that has all the parts, in the layout every Unix file system descends from: a superblock, allocation bitmaps, an inode table, and data blocks. It lives in one file (a disk image); blocks are 1,024 bytes; everything is little-endian.

```text
 block 0      block 1       blocks 2..         next blocks         data_start ..
 +----------+-------------+------------------+------------------+-------------------------+
 | super    | inode       | block bitmap     | inode table      | data blocks             |
 | block    | bitmap      | (1 bit / block)  | (64-byte inodes) | (files, directories,    |
 |          | (1 bit/ino) |                  |                  |  indirect blocks)       |
 +----------+-------------+------------------+------------------+-------------------------+
```

**The superblock** (the first 64 bytes of block 0; the rest of the block is zero) says where everything else is, and checks itself:

| Offset | Size | Field |
|---:|---:|---|
| 0 | 4 | magic `TFS1` |
| 4 | 2 | version (1) |
| 6 | 2 | block size (1024) |
| 8 | 4 | total blocks |
| 12 | 4 | inode count |
| 16, 20, 24, 28 | 4 each | first block of the inode bitmap, block bitmap, inode table, data area |
| 32, 36 | 4 each | free blocks, free inodes |
| 40 | 4 | root inode number (1) |
| 44 | 4 | creation time |
| 60 | 4 | CRC-32 of bytes 0..59 |

**An inode** is 64 bytes: mode (2), link count (2), size (4), modification time (4), twelve direct block numbers (48) and one indirect block number (4). A file of up to 12 blocks (12 KiB) is found through the direct pointers; beyond that, the indirect block is a table of 256 more block numbers. The largest file is therefore (12 + 256) x 1,024 = <!-- expect: python3 -c "print((12+256)*1024)" => 274432 -->274432 bytes. Inode numbers start at 1 (inode 0 means "none" in a directory entry); inode *n* is at index *n - 1* of the table.

**A directory** is a file of 32-byte entries: a 4-byte inode number (0 = unused slot) and a 28-byte name, NUL-padded, so a name has at most 27 bytes. There is no `.` or `..` entry: the tools resolve paths from the root.

```text
 inode 3  (/README)                          a directory entry (32 bytes)
 +--------+--------+--------+--------+       +-----------+------------------------------+
 | mode   | links  | size   | mtime  |       | ino (4)   | name, NUL padded (28)        |
 | 0o100644 |  1   |   12   | ...    |       |    3      | R E A D M E \0 \0 ...        |
 +--------+--------+--------+--------+       +-----------+------------------------------+
 | direct[0] -> block B, the rest 0   |
 | indirect       -> 0                |
 +-------------------------------------+
```

**Bitmaps** record what is in use. Bit *i* of the block bitmap is block *i* of the image (the metadata blocks are marked used when the file system is made); bit *n - 1* of the inode bitmap is inode *n*.

<!-- run: ./zig-out/bin/tfs info out/demo.img -->
```console
$ ./zig-out/bin/tfs info out/demo.img
magic            TFS1
block size       1024
total blocks     256
inodes           32
free blocks      206
free inodes      27
root inode       1
block 0          superblock
block 1          inode bitmap
blocks 2..2     block bitmap
blocks 3..4     inode table
blocks 5..255   data
```

`demo_tfs.sh` builds the image of this chapter the same way every time (fixed times, fixed contents), so the numbers are stable. The image is 256 blocks, 32 inodes: block 0 is the superblock, block 1 the inode bitmap, block 2 the block bitmap, blocks 3-4 the 32 x 64 = 2,048 bytes of inodes, and the data area starts at block 5.

## 10.8 Building it: the library

`src/tfs.zig` is the whole file system, about 500 lines. The parts worth reading are the three that everything else rests on. The superblock encodes and decodes itself, and refuses to be read if the checksum or the geometry is wrong:

<!-- listing: src/tfs.zig:62-82 -->
```zig
    fn decode(b: *const [block_size]u8) Error!Super {
        if (!std.mem.eql(u8, b[0..4], magic)) return error.NotTfs;
        if (r16(b, 4) != 1 or r16(b, 6) != block_size) return error.BadSuperblock;
        if (r32(b, 60) != std.hash.Crc32.hash(b[0..60])) return error.BadSuperblock;
        const s: Super = .{
            .total_blocks = r32(b, 8),
            .inode_count = r32(b, 12),
            .inode_bitmap_start = r32(b, 16),
            .block_bitmap_start = r32(b, 20),
            .inode_table_start = r32(b, 24),
            .data_start = r32(b, 28),
            .free_blocks = r32(b, 32),
            .free_inodes = r32(b, 36),
            .root = r32(b, 40),
            .mtime = r32(b, 44),
        };
        // the regions must be inside the image and in order
        if (s.inode_count == 0 or s.inode_count > bits_per_block) return error.BadSuperblock;
        if (!(s.inode_bitmap_start < s.block_bitmap_start and s.block_bitmap_start < s.inode_table_start and
            s.inode_table_start < s.data_start and s.data_start < s.total_blocks)) return error.BadSuperblock;
        return s;
```

**`bmap`** maps "block *k* of this file" to "block number in the image", allocating on request. It is the only code that knows about direct and indirect blocks:

<!-- listing: src/tfs.zig:267-286 -->
```zig
    fn bmap(img: *Image, inode: *Inode, idx: u32, alloc: bool) Error!u32 {
        if (idx < n_direct) {
            if (inode.direct[idx] == 0 and alloc) inode.direct[idx] = try img.allocBlock();
            return inode.direct[idx];
        }
        const k = idx - n_direct;
        if (k >= ptrs_per_block) return error.FileTooBig;
        if (inode.indirect == 0) {
            if (!alloc) return 0;
            inode.indirect = try img.allocBlock();
        }
        var tbl: [block_size]u8 = undefined;
        try img.readBlock(inode.indirect, &tbl);
        var blk = r32(&tbl, 4 * k);
        if (blk == 0 and alloc) {
            blk = try img.allocBlock();
            w32(&tbl, 4 * k, blk);
            try img.writeBlock(inode.indirect, &tbl);
        }
        return blk;
```

Allocation scans the bitmap for a clear bit, sets it, decrements the free count in memory, and zeroes the new block. And the rule that makes the whole library trustworthy: **space is checked before anything is changed**.

<!-- listing: src/tfs.zig:489-508 -->
```zig
    pub fn put(img: *Image, gpa: std.mem.Allocator, path: []const u8, data: []const u8, now: u32) Error!void {
        const sp = splitParent(path);
        if (sp.name.len == 0 or sp.name.len > name_max) return error.NameTooLong;
        const parent = try img.lookup(gpa, sp.parent);
        if (!(try img.readInode(parent)).isDir()) return error.NotDir;
        if (data.len > max_file_size) return error.FileTooBig;
        if (try img.dirFind(gpa, parent, sp.name)) |existing| {
            const old = try img.readInode(existing);
            if (!old.isReg()) return error.IsDir;
            if (blocksFor(data.len) > img.sb.free_blocks + try img.blocksOwned(old)) return error.NoSpace;
            try img.writeAll(existing, data, now);
        } else {
            if (img.sb.free_inodes == 0) return error.NoInodes;
            if (blocksFor(data.len) + 1 > img.sb.free_blocks) return error.NoSpace; // +1: the directory may need a block for the entry
            const ino = try img.allocInode();
            try img.writeInode(ino, .{ .mode = S_IFREG | 0o644, .links = 1, .mtime = now });
            try img.writeAll(ino, data, now);
            try img.dirAdd(gpa, parent, sp.name, ino, now);
        }
        try img.flushSuper();
```

If `put` ran out of blocks half-way through a file, it would leave an allocated inode and some allocated blocks that no directory entry reaches: a leak. So it works out the blocks it needs first (the data blocks plus the indirect block, plus one for the directory entry), refuses with `NoSpace` if they are not free, and only then starts. The same goes for names: a name longer than 27 bytes is refused before an inode is allocated. The first draft of this library did it the other way round (allocate, then fail), which leaks; I saw it while writing `fsck`, whose "leaked" message describes exactly that case, and section 10.10 proves the corrected claims. First, use it.

<!-- run: ./zig-out/bin/tfs ls out/demo.img -->
```console
$ ./zig-out/bin/tfs ls out/demo.img
-      12 README
-   40000 big.bin
d      32 notes/
```

<!-- run: ./zig-out/bin/tfs tree out/demo.img -->
```console
$ ./zig-out/bin/tfs tree out/demo.img
/
  README (12 bytes)
  big.bin (40000 bytes)
  notes/
    b.txt (12 bytes)
```

`/big.bin` is 40,000 bytes: it needs 40 data blocks, 12 through direct pointers and 28 through the indirect block.

```text
 inode 5 (/big.bin, 40000 bytes)
 direct[0..11] ----> blocks  B0 B1 B2 ... B11          (12 x 1024 = 12288 bytes)
 indirect ----> [ B12 | B13 | ... | B39 | 0 | ... ]     (28 more blocks listed in one block)
                  ^ 256 slots, 28 used                   total 40 blocks = 40960 >= 40000
```

## 10.9 Checking it: fsck

A file system can be damaged by a crash between two writes, by a bug, by a failing disk. **fsck** reads the structures and checks that they agree with each other. TFS1's `fsck` walks the tree from the root and checks: every block an inode claims is inside the data area and claimed once; every directory entry points to a valid inode; each inode's link count equals the number of entries pointing to it; the bitmaps equal what the walk found (a block marked used that nobody owns is a *leak*; a block owned but marked free is worse, because the next allocation would hand it out a second time); and the free counters in the superblock equal the bitmaps.

<!-- run: ./zig-out/bin/tfs fsck out/demo.img -->
```console
$ ./zig-out/bin/tfs fsck out/demo.img
5 inodes in use (2 directories, 3 files), 50 blocks in use of 256
clean
```

A checker that only ever says "clean" proves nothing, so `corrupt.py` damages an image in six exact ways and `test_tfs.py` requires `fsck` to notice each one. Here is one: the link count of a file raised from 1 to 3.

<!-- run[1]: cp out/demo.img out/damaged.img && python3 corrupt.py out/damaged.img link-count && ./zig-out/bin/tfs fsck out/damaged.img -->
```console
$ cp out/demo.img out/damaged.img && python3 corrupt.py out/damaged.img link-count && ./zig-out/bin/tfs fsck out/damaged.img
problem: inode 3: link count 3, but 1 directory entries point to it
5 inodes in use (2 directories, 3 files), 50 blocks in use of 256
1 problems
```

The other five are a forgotten inode in the inode bitmap, a leaked block, a lie in the free count, a direct pointer into the inode table, and two files sharing a block. A seventh damage, a flipped bit in the superblock, is refused earlier still: `Image.open` fails with `BadSuperblock` before anything else is read.

## 10.10 Testing a file system

Four independent checks stand behind the claim "this works":

1. **A model.** `fuzz_tfs.py` runs random sequences of `mkdir`, `put`, `rm` and `get` against the `tfs` tool and against a Python dictionary, and requires the same errors and the same final tree. The model encodes the *meaning* (a path through a file is `NotDir`; a missing name is `NotFound`), so a wrong answer in either place shows.
2. **A second reader.** `tfs_read.py` is a reader for the image written from the layout table of section 10.7 alone, sharing no code with `tfs.zig`. If the two ever disagree about an image, the code or the table is wrong. It found nothing wrong here, but the first draft of the fuzzer found the fuzzer's bugs (a trailing `/` and a file in the middle of a path), which is the value of having a model whose rules you must state.
3. **Damage.** The six corruptions above, each of which `fsck` must report.
4. **A control.** The fuzzer runs a second time against a model with a deliberate error (it pretends a big file cannot be removed) and must report a difference. A test that cannot fail proves nothing.

<!-- run: python3 fuzz_tfs.py 20 -->
```console
$ python3 fuzz_tfs.py 20
20 random sequences: tool, model and independent reader agree
```

<!-- run: python3 test_tfs.py -->
```console
$ python3 test_tfs.py
pass  two builds with fixed times are identical
pass  the demo image is clean
pass  the independent reader prints the same tree
pass  the independent reader returns the 40000 bytes of big.bin
pass  fsck finds damage: inode-bitmap
pass  fsck finds damage: block-bitmap
pass  fsck finds damage: link-count
pass  fsck finds damage: free-count
pass  fsck finds damage: metadata-block
pass  fsck finds damage: shared-block
pass  a damaged superblock is refused before anything else is read
pass  filling a 40-block image stops with NoSpace
pass  a refused put leaves the image byte-identical
pass  the full image is still clean
pass  after removing a file the space can be used again
pass  and the image is clean
pass  a 28-byte name is refused
pass  the refusal allocated nothing (no leak)
```

The full-image test makes the library's promise concrete. It fills a 40-block image until `put` says `NoSpace`, checks that the refused `put` left the image **byte-identical**, that `fsck` is still clean, that removing a file frees space that can be used again, and that a 28-byte name leaks no inode.

**Reproducibility.** The tools take `--time T` for the stored times, so two builds of `out/demo.img` are the same bytes: the checksum is <!-- expect: sha256sum out/demo.img => 9299bc16f4673787d5c61d1c9b9c4ab1830b8bfc9b3dcc4a239bc0dedf1ed08c -->`9299bc16f4673787d5c61d1c9b9c4ab1830b8bfc9b3dcc4a239bc0dedf1ed08c`. (That number depends on this program's layout and on `mkfs` and `put` writing the same blocks in the same way. It is a fingerprint of this chapter's code, not a property of file systems.)

> **What this file system does not do.** It has no journal, so a crash between the two writes of an operation can leave the damage `fsck` describes; no permissions or owners (the mode is stored and never checked); no timestamps beyond one; no hard-link command (the link count is checked, but nothing creates a second name); no growth of directories past the file-size limit; and one process at a time. Real file systems add these one at a time, and each addition is a chapter of its own.

## 10.11 Guided exercises

Each has a solution in `book_003/exercises/solutions/ch10/` and is re-derived by `check_ch10.py`. Build the chapter first.

1. **Two writers.** Open one file twice, write `AAAA` through the first descriptor and `BB` through the second. What are the contents? What if both are opened with `O_APPEND`? Predict, then run (`ex1_overwrite.zig`).
2. **`zstat`.** Write a program that prints `TYPE MODE NLINK SIZE` for each path it is given, without following a final symbolic link, and check it against `stat -c '%F %a %h %s'` on the files of `out/tree`.
3. **`zdu`.** Write a program that prints the total size of the regular files below a directory, counting a file once however many names it has, and not following links. What is the answer for `out/tree`? Why is `README.hard` the reason the exercise is interesting?
4. **An image by hand.** Using only `xxd` and the layout of section 10.7, find the inode of `/notes/b.txt` in `out/demo.img`, its size, and the block holding its contents; and say how `/big.bin` is stored. Check with `tfs_read.py`.
5. **Limits.** What is the largest file TFS1 can hold? Put a file of exactly that size into an image and then one byte more. What does the second `put` say, and what has it changed in the image?
6. **A lost entry.** Zero the 32-byte directory entry of `/README` in a copy of `out/demo.img` by hand. What does `fsck` report, and why are there two different messages for one lost file?

## 10.12 Independent challenge: `cp` inside an image

The `tfs` tool has no command to copy a file from one place in the image to another. Write one (`challenge_cp.zig`, using the library's `get` and `put`). Requirements: the copy is a different inode with the same bytes; `fsck` stays clean; a copy that cannot be made (the destination directory does not exist, or there is no space) leaves the image **byte-identical**. Then decide: does the library need a change to make the last requirement true, or does it already hold? Defend the answer with a test.

## 10.13 Documentation exercise

1. In `man 2 open`, find what `O_EXCL` does when the final component of the path is a symbolic link. Verify it with a dangling link.
2. In `man 2 getdents`, find what `d_type` can be and what a portable program must do about `DT_UNKNOWN`. Does either file system on your machine ever return it?
3. In `man 2 statx`, find what `stx_size` means for a directory, and say why `zls` prints `-` there.

## 10.14 Summary

- A file descriptor indexes a per-process table; it points at an open file description (offset, flags), which points at an inode. `dup` shares the description; opening twice does not.
- `statx` returns the metadata; the mode is a type, three special bits and three triples of `rwx`; the first matching class (owner, then group, then other) decides.
- A directory is a file of (name, inode) pairs; `getdents64` returns them unsorted; a walker identifies directories by (device, inode) to survive links that point back up.
- The mount table (`/proc/self/mountinfo`) lists stored and virtual file systems; virtual ones have no stored size.
- A file system is a superblock, bitmaps, an inode table and data blocks. TFS1 shows each part in about 500 lines, and four tests (a model, a second reader, damage, a control) justify trusting it.
- **Check before you change:** an operation that can fail halfway must test its resources first, or it leaves leaks that only `fsck` finds.

**What to carry forward.** `sys.zig` and `fsutil.zig` are the system-call layer of Chapters 11 and 12; `tfs.zig` and the `tfs` tool are the file system that Chapter 11 puts inside a partitioned disk image and that Project 3 turns into a complete image tool. The habit to keep: every structure you read or write has a documented layout, a second reader, and a checker that has been shown to fail.
