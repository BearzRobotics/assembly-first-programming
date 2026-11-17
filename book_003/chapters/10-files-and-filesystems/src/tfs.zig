//! tfs.zig: TFS1, a small file system of our own design, stored in an ordinary file (a disk image).
//! The layout is documented in the chapter (section 10.7). Everything is little-endian. Blocks are 1024 bytes.
//!
//!   block 0            superblock (the first 64 bytes; the rest is zero)
//!   block 1            inode bitmap   (bit n is inode n+1: inode numbers start at 1; the root is inode 1)
//!   blocks 2 ..        block bitmap   (one bit per block of the image, metadata blocks included)
//!   next blocks        inode table    (64-byte inodes, inode n at index n-1)
//!   data_start ..      data blocks    (file contents, directory contents, indirect blocks)
const std = @import("std");
const sys = @import("sys");

pub const magic = "TFS1";
pub const block_size = 1024;
pub const inode_size = 64;
pub const dirent_size = 32;
pub const name_max = 27; // the name field is 28 bytes and is NUL-terminated
pub const n_direct = 12;
pub const ptrs_per_block = block_size / 4;
pub const max_file_size = (n_direct + ptrs_per_block) * block_size;
pub const root_ino = 1;
pub const bits_per_block = block_size * 8;

pub const S_IFMT: u16 = 0o170000;
pub const S_IFDIR: u16 = 0o040000;
pub const S_IFREG: u16 = 0o100000;

pub const Error = sys.Error || std.mem.Allocator.Error || error{
    NotTfs, BadSuperblock, NoSpace, NoInodes, NameTooLong, NotFound, Exists, NotDir, IsDir, NotEmpty, FileTooBig, Corrupt, BadArgument,
};

pub const Super = struct {
    total_blocks: u32,
    inode_count: u32,
    inode_bitmap_start: u32,
    block_bitmap_start: u32,
    inode_table_start: u32,
    data_start: u32,
    free_blocks: u32,
    free_inodes: u32,
    root: u32,
    mtime: u32,

    fn encode(s: Super) [block_size]u8 {
        var b: [block_size]u8 = @splat(0);
        @memcpy(b[0..4], magic);
        w16(&b, 4, 1);
        w16(&b, 6, block_size);
        w32(&b, 8, s.total_blocks);
        w32(&b, 12, s.inode_count);
        w32(&b, 16, s.inode_bitmap_start);
        w32(&b, 20, s.block_bitmap_start);
        w32(&b, 24, s.inode_table_start);
        w32(&b, 28, s.data_start);
        w32(&b, 32, s.free_blocks);
        w32(&b, 36, s.free_inodes);
        w32(&b, 40, s.root);
        w32(&b, 44, s.mtime);
        w32(&b, 60, std.hash.Crc32.hash(b[0..60]));
        return b;
    }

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
    }
};

pub const Inode = struct {
    mode: u16 = 0,
    links: u16 = 0,
    size: u32 = 0,
    mtime: u32 = 0,
    direct: [n_direct]u32 = @splat(0),
    indirect: u32 = 0,

    fn encode(i: Inode) [inode_size]u8 {
        var b: [inode_size]u8 = @splat(0);
        w16(&b, 0, i.mode);
        w16(&b, 2, i.links);
        w32(&b, 4, i.size);
        w32(&b, 8, i.mtime);
        for (i.direct, 0..) |d, k| w32(&b, 12 + 4 * k, d);
        w32(&b, 60, i.indirect);
        return b;
    }
    fn decode(b: *const [inode_size]u8) Inode {
        var i: Inode = .{ .mode = r16(b, 0), .links = r16(b, 2), .size = r32(b, 4), .mtime = r32(b, 8), .indirect = r32(b, 60) };
        for (&i.direct, 0..) |*d, k| d.* = r32(b, 12 + 4 * k);
        return i;
    }
    pub fn isDir(i: Inode) bool {
        return i.mode & S_IFMT == S_IFDIR;
    }
    pub fn isReg(i: Inode) bool {
        return i.mode & S_IFMT == S_IFREG;
    }
};

pub const Entry = struct { ino: u32, name: []const u8 };

fn w16(b: []u8, off: usize, v: u16) void {
    std.mem.writeInt(u16, b[off..][0..2], v, .little);
}
fn w32(b: []u8, off: usize, v: u32) void {
    std.mem.writeInt(u32, b[off..][0..4], v, .little);
}
fn r16(b: []const u8, off: usize) u16 {
    return std.mem.readInt(u16, b[off..][0..2], .little);
}
fn r32(b: []const u8, off: usize) u32 {
    return std.mem.readInt(u32, b[off..][0..4], .little);
}

fn divCeil(a: u32, b: u32) u32 {
    return (a + b - 1) / b;
}

pub const Image = struct {
    fd: sys.Fd,
    sb: Super,

    /// Lay a new file system on the open file `fd`, which must be `total_blocks * 1024` bytes long (the caller truncates it).
    pub fn format(fd: sys.Fd, total_blocks: u32, inode_count: u32, now: u32) Error!Image {
        if (inode_count == 0 or inode_count > bits_per_block) return error.BadArgument;
        const n_bbm = divCeil(total_blocks, bits_per_block);
        const n_itab = divCeil(inode_count * inode_size, block_size);
        const ibm = 1;
        const bbm = ibm + 1;
        const itab = bbm + n_bbm;
        const data = itab + n_itab;
        if (total_blocks < data + 2) return error.NoSpace;
        var img: Image = .{ .fd = fd, .sb = .{
            .total_blocks = total_blocks,
            .inode_count = inode_count,
            .inode_bitmap_start = ibm,
            .block_bitmap_start = bbm,
            .inode_table_start = itab,
            .data_start = data,
            .free_blocks = total_blocks - data,
            .free_inodes = inode_count,
            .root = root_ino,
            .mtime = now,
        } };
        const zero: [block_size]u8 = @splat(0);
        for (0..data) |blk| try sys.pwriteAll(fd, &zero, @as(u64, blk) * block_size); // metadata blocks start zeroed
        for (0..data) |blk| try img.setBit(bbm, @intCast(blk), true); // blocks 0..data_start-1 are in use
        const root = try img.allocInode();
        std.debug.assert(root == root_ino);
        try img.writeInode(root, .{ .mode = S_IFDIR | 0o755, .links = 1, .mtime = now });
        try img.flushSuper();
        return img;
    }

    pub fn open(fd: sys.Fd) Error!Image {
        var b: [block_size]u8 = undefined;
        try sys.preadAll(fd, &b, 0);
        const sb = try Super.decode(&b);
        const st = try sys.fstatx(fd);
        if (st.size < @as(u64, sb.total_blocks) * block_size) return error.BadSuperblock; // the file is shorter than the superblock says
        return .{ .fd = fd, .sb = sb };
    }

    pub fn flushSuper(img: *Image) Error!void {
        const b = img.sb.encode();
        try sys.pwriteAll(img.fd, &b, 0);
    }

    // ---- blocks and bitmaps ------------------------------------------------------------------------------------

    pub fn readBlock(img: *Image, blk: u32, buf: *[block_size]u8) Error!void {
        if (blk >= img.sb.total_blocks) return error.Corrupt;
        try sys.preadAll(img.fd, buf, @as(u64, blk) * block_size);
    }
    pub fn writeBlock(img: *Image, blk: u32, buf: *const [block_size]u8) Error!void {
        if (blk >= img.sb.total_blocks) return error.Corrupt;
        try sys.pwriteAll(img.fd, buf, @as(u64, blk) * block_size);
    }

    pub fn getBit(img: *Image, start: u32, bit: u32) Error!bool {
        var byte: [1]u8 = undefined;
        try sys.preadAll(img.fd, &byte, @as(u64, start) * block_size + bit / 8);
        return byte[0] & (@as(u8, 1) << @intCast(bit % 8)) != 0;
    }
    pub fn setBit(img: *Image, start: u32, bit: u32, value: bool) Error!void {
        var byte: [1]u8 = undefined;
        const off = @as(u64, start) * block_size + bit / 8;
        try sys.preadAll(img.fd, &byte, off);
        const mask = @as(u8, 1) << @intCast(bit % 8);
        byte[0] = if (value) byte[0] | mask else byte[0] & ~mask;
        try sys.pwriteAll(img.fd, &byte, off);
    }

    fn findClear(img: *Image, start: u32, nbits: u32, from: u32) Error!?u32 {
        var buf: [block_size]u8 = undefined;
        var bit = from;
        while (bit < nbits) {
            const blk = start + bit / bits_per_block;
            try sys.preadAll(img.fd, &buf, @as(u64, blk) * block_size);
            while (bit < nbits and bit / bits_per_block == (blk - start)) : (bit += 1) {
                const i = bit % bits_per_block;
                if (buf[i / 8] & (@as(u8, 1) << @intCast(i % 8)) == 0) return bit;
            }
        }
        return null;
    }

    pub fn allocBlock(img: *Image) Error!u32 {
        const blk = (try img.findClear(img.sb.block_bitmap_start, img.sb.total_blocks, img.sb.data_start)) orelse return error.NoSpace;
        try img.setBit(img.sb.block_bitmap_start, blk, true);
        img.sb.free_blocks -= 1;
        const zero: [block_size]u8 = @splat(0);
        try img.writeBlock(blk, &zero);
        return blk;
    }
    pub fn freeBlock(img: *Image, blk: u32) Error!void {
        try img.setBit(img.sb.block_bitmap_start, blk, false);
        img.sb.free_blocks += 1;
    }
    /// Returns the inode NUMBER (index + 1).
    pub fn allocInode(img: *Image) Error!u32 {
        const idx = (try img.findClear(img.sb.inode_bitmap_start, img.sb.inode_count, 0)) orelse return error.NoInodes;
        try img.setBit(img.sb.inode_bitmap_start, idx, true);
        img.sb.free_inodes -= 1;
        return idx + 1;
    }
    pub fn freeInode(img: *Image, ino: u32) Error!void {
        try img.setBit(img.sb.inode_bitmap_start, ino - 1, false);
        try img.writeInode(ino, .{});
        img.sb.free_inodes += 1;
    }

    // ---- inodes ------------------------------------------------------------------------------------------------

    fn inodeOffset(img: *Image, ino: u32) Error!u64 {
        if (ino == 0 or ino > img.sb.inode_count) return error.Corrupt;
        return @as(u64, img.sb.inode_table_start) * block_size + @as(u64, ino - 1) * inode_size;
    }
    pub fn readInode(img: *Image, ino: u32) Error!Inode {
        var b: [inode_size]u8 = undefined;
        try sys.preadAll(img.fd, &b, try img.inodeOffset(ino));
        return Inode.decode(&b);
    }
    pub fn writeInode(img: *Image, ino: u32, inode: Inode) Error!void {
        const b = inode.encode();
        try sys.pwriteAll(img.fd, &b, try img.inodeOffset(ino));
    }

    /// The block holding file block `idx` of `inode`, allocating it (and the indirect block) when `alloc`; 0 if absent.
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
    }

    /// Give back every block of the file (data and indirect) and make it empty.
    fn truncateAll(img: *Image, inode: *Inode) Error!void {
        for (&inode.direct) |*d| {
            if (d.* != 0) try img.freeBlock(d.*);
            d.* = 0;
        }
        if (inode.indirect != 0) {
            var tbl: [block_size]u8 = undefined;
            try img.readBlock(inode.indirect, &tbl);
            for (0..ptrs_per_block) |k| {
                const blk = r32(&tbl, 4 * k);
                if (blk != 0) try img.freeBlock(blk);
            }
            try img.freeBlock(inode.indirect);
            inode.indirect = 0;
        }
        inode.size = 0;
    }

    /// Read the whole contents of an inode (file or directory) into memory.
    pub fn readAll(img: *Image, gpa: std.mem.Allocator, ino: u32) Error![]u8 {
        var inode = try img.readInode(ino);
        const data = try gpa.alloc(u8, inode.size);
        errdefer gpa.free(data);
        var blockbuf: [block_size]u8 = undefined;
        var done: usize = 0;
        var idx: u32 = 0;
        while (done < data.len) : (idx += 1) {
            const blk = try img.bmap(&inode, idx, false);
            const n = @min(block_size, data.len - done);
            if (blk == 0) {
                @memset(data[done..][0..n], 0); // a hole reads as zeros
            } else {
                try img.readBlock(blk, &blockbuf);
                @memcpy(data[done..][0..n], blockbuf[0..n]);
            }
            done += n;
        }
        return data;
    }

    /// Replace the contents of an inode with `data`.
    fn writeAll(img: *Image, ino: u32, data: []const u8, now: u32) Error!void {
        if (data.len > max_file_size) return error.FileTooBig;
        var inode = try img.readInode(ino);
        try img.truncateAll(&inode);
        var blockbuf: [block_size]u8 = undefined;
        var done: usize = 0;
        var idx: u32 = 0;
        while (done < data.len) : (idx += 1) {
            const blk = try img.bmap(&inode, idx, true);
            const n = @min(block_size, data.len - done);
            @memset(&blockbuf, 0);
            @memcpy(blockbuf[0..n], data[done..][0..n]);
            try img.writeBlock(blk, &blockbuf);
            done += n;
        }
        inode.size = @intCast(data.len);
        inode.mtime = now;
        try img.writeInode(ino, inode);
    }

    // ---- directories and paths ---------------------------------------------------------------------------------

    pub fn readdir(img: *Image, gpa: std.mem.Allocator, dir_ino: u32) Error![]Entry {
        const dir = try img.readInode(dir_ino);
        if (!dir.isDir()) return error.NotDir;
        const data = try img.readAll(gpa, dir_ino);
        defer gpa.free(data);
        var list: std.ArrayList(Entry) = .empty;
        errdefer {
            for (list.items) |e| gpa.free(e.name);
            list.deinit(gpa);
        }
        var off: usize = 0;
        while (off + dirent_size <= data.len) : (off += dirent_size) {
            const ino = r32(data, off);
            if (ino == 0) continue;
            const raw = data[off + 4 ..][0..28];
            const len = std.mem.indexOfScalar(u8, raw, 0) orelse 28;
            try list.append(gpa, .{ .ino = ino, .name = try gpa.dupe(u8, raw[0..len]) });
        }
        return list.toOwnedSlice(gpa);
    }
    pub fn freeEntries(gpa: std.mem.Allocator, entries: []Entry) void {
        for (entries) |e| gpa.free(e.name);
        gpa.free(entries);
    }

    fn dirFind(img: *Image, gpa: std.mem.Allocator, dir_ino: u32, name: []const u8) Error!?u32 {
        const entries = try img.readdir(gpa, dir_ino);
        defer freeEntries(gpa, entries);
        for (entries) |e| if (std.mem.eql(u8, e.name, name)) return e.ino;
        return null;
    }

    fn dirAdd(img: *Image, gpa: std.mem.Allocator, dir_ino: u32, name: []const u8, ino: u32, now: u32) Error!void {
        if (name.len == 0 or name.len > name_max or std.mem.indexOfScalar(u8, name, '/') != null) return error.NameTooLong;
        var dir = try img.readInode(dir_ino);
        const data = try img.readAll(gpa, dir_ino);
        defer gpa.free(data);
        var slot: usize = data.len; // append unless a deleted slot is free
        var off: usize = 0;
        while (off + dirent_size <= data.len) : (off += dirent_size) {
            if (r32(data, off) == 0) {
                slot = off;
                break;
            }
        }
        var entry: [dirent_size]u8 = @splat(0);
        w32(&entry, 0, ino);
        @memcpy(entry[4..][0..name.len], name);
        // write the 32 bytes at `slot` through the block map
        const idx: u32 = @intCast(slot / block_size);
        const blk = try img.bmap(&dir, idx, true);
        var blockbuf: [block_size]u8 = undefined;
        try img.readBlock(blk, &blockbuf);
        @memcpy(blockbuf[slot % block_size ..][0..dirent_size], &entry);
        try img.writeBlock(blk, &blockbuf);
        if (slot == data.len) dir.size += dirent_size;
        dir.mtime = now;
        try img.writeInode(dir_ino, dir);
    }

    fn dirRemove(img: *Image, gpa: std.mem.Allocator, dir_ino: u32, name: []const u8, now: u32) Error!void {
        var dir = try img.readInode(dir_ino);
        const data = try img.readAll(gpa, dir_ino);
        defer gpa.free(data);
        var off: usize = 0;
        while (off + dirent_size <= data.len) : (off += dirent_size) {
            if (r32(data, off) == 0) continue;
            const raw = data[off + 4 ..][0..28];
            const len = std.mem.indexOfScalar(u8, raw, 0) orelse 28;
            if (!std.mem.eql(u8, raw[0..len], name)) continue;
            const blk = try img.bmap(&dir, @intCast(off / block_size), false);
            var blockbuf: [block_size]u8 = undefined;
            try img.readBlock(blk, &blockbuf);
            @memset(blockbuf[off % block_size ..][0..dirent_size], 0);
            try img.writeBlock(blk, &blockbuf);
            dir.mtime = now;
            try img.writeInode(dir_ino, dir);
            return;
        }
        return error.NotFound;
    }

    /// Resolve an absolute path ("/", "/a/b") to an inode number.
    pub fn lookup(img: *Image, gpa: std.mem.Allocator, path: []const u8) Error!u32 {
        var ino: u32 = img.sb.root;
        var it = std.mem.tokenizeScalar(u8, path, '/');
        while (it.next()) |part| {
            ino = (try img.dirFind(gpa, ino, part)) orelse return error.NotFound;
        }
        return ino;
    }

    fn splitParent(path: []const u8) struct { parent: []const u8, name: []const u8 } {
        const trimmed = std.mem.trimEnd(u8, path, "/");
        const slash = std.mem.lastIndexOfScalar(u8, trimmed, '/') orelse return .{ .parent = "/", .name = trimmed };
        return .{ .parent = trimmed[0 .. slash + 1], .name = trimmed[slash + 1 ..] };
    }

    pub fn mkdir(img: *Image, gpa: std.mem.Allocator, path: []const u8, now: u32) Error!void {
        const sp = splitParent(path);
        if (sp.name.len == 0 or sp.name.len > name_max) return error.NameTooLong; // checked first: nothing may be allocated before a refusal
        const parent = try img.lookup(gpa, sp.parent);
        if (!(try img.readInode(parent)).isDir()) return error.NotDir;
        if ((try img.dirFind(gpa, parent, sp.name)) != null) return error.Exists;
        if (img.sb.free_inodes == 0) return error.NoInodes;
        if (img.sb.free_blocks == 0) return error.NoSpace; // the parent directory may need a block for the entry
        const ino = try img.allocInode();
        try img.writeInode(ino, .{ .mode = S_IFDIR | 0o755, .links = 1, .mtime = now });
        try img.dirAdd(gpa, parent, sp.name, ino, now);
        try img.flushSuper();
    }

    /// Blocks needed to store `len` bytes: data blocks, plus the indirect block when the data does not fit in the direct ones.
    pub fn blocksFor(len: usize) u32 {
        const data: u32 = @intCast((len + block_size - 1) / block_size);
        return data + @as(u32, if (data > n_direct) 1 else 0);
    }

    /// Blocks an inode owns now (data blocks and the indirect block).
    fn blocksOwned(img: *Image, inode: Inode) Error!u32 {
        var n: u32 = 0;
        for (inode.direct) |d| {
            if (d != 0) n += 1;
        }
        if (inode.indirect != 0) {
            n += 1;
            var tbl: [block_size]u8 = undefined;
            try img.readBlock(inode.indirect, &tbl);
            for (0..ptrs_per_block) |k| {
                if (r32(&tbl, 4 * k) != 0) n += 1;
            }
        }
        return n;
    }

    /// Create the file or replace its contents. Space is checked BEFORE anything is changed, so a failed put leaves the image as it was.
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
    }

    pub fn get(img: *Image, gpa: std.mem.Allocator, path: []const u8) Error![]u8 {
        const ino = try img.lookup(gpa, path);
        if (!(try img.readInode(ino)).isReg()) return error.IsDir;
        return img.readAll(gpa, ino);
    }

    /// Remove a file, or an empty directory.
    pub fn remove(img: *Image, gpa: std.mem.Allocator, path: []const u8, now: u32) Error!void {
        const sp = splitParent(path);
        const parent = try img.lookup(gpa, sp.parent);
        const ino = (try img.dirFind(gpa, parent, sp.name)) orelse return error.NotFound;
        var inode = try img.readInode(ino);
        if (inode.isDir()) {
            const es = try img.readdir(gpa, ino);
            defer freeEntries(gpa, es);
            if (es.len != 0) return error.NotEmpty;
        }
        try img.dirRemove(gpa, parent, sp.name, now);
        try img.truncateAll(&inode);
        try img.freeInode(ino);
        try img.flushSuper();
    }

    // ---- fsck --------------------------------------------------------------------------------------------------

    pub const Report = struct {
        problems: std.ArrayList([]const u8) = .empty,
        inodes_used: u32 = 0,
        blocks_used: u32 = 0,
        files: u32 = 0,
        dirs: u32 = 0,
    };

    /// Check the structure: the superblock was checked by `open`. Messages are allocated from `arena`.
    pub fn fsck(img: *Image, arena: std.mem.Allocator) Error!Report {
        var rep: Report = .{};
        const sb = img.sb;
        const ino_refs = try arena.alloc(u16, sb.inode_count + 1); // references found, by inode number
        @memset(ino_refs, 0);
        const blk_owner = try arena.alloc(u32, sb.total_blocks); // inode owning each block (0 none)
        @memset(blk_owner, 0);
        const seen_dir = try arena.alloc(bool, sb.inode_count + 1);
        @memset(seen_dir, false);

        ino_refs[sb.root] = 1;
        var stack: std.ArrayList(u32) = .empty;
        try stack.append(arena, sb.root);
        var reached: std.ArrayList(u32) = .empty;
        while (stack.pop()) |ino| {
            if (seen_dir[ino]) continue;
            seen_dir[ino] = true;
            const inode = try img.readInode(ino);
            try reached.append(arena, ino);
            if (!inode.isDir() and !inode.isReg()) {
                try rep.problems.append(arena, try std.fmt.allocPrint(arena, "inode {d}: mode {o} is neither a file nor a directory", .{ ino, inode.mode }));
                continue;
            }
            try img.checkBlocks(arena, &rep, ino, inode, blk_owner);
            if (!inode.isDir()) continue;
            const entries = img.readdir(arena, ino) catch {
                try rep.problems.append(arena, try std.fmt.allocPrint(arena, "directory {d}: contents unreadable", .{ino}));
                continue;
            };
            for (entries) |e| {
                if (e.ino == 0 or e.ino > sb.inode_count) {
                    try rep.problems.append(arena, try std.fmt.allocPrint(arena, "directory {d}: entry \"{s}\" points to inode {d}, outside 1..{d}", .{ ino, e.name, e.ino, sb.inode_count }));
                    continue;
                }
                ino_refs[e.ino] += 1;
                if (!seen_dir[e.ino]) try stack.append(arena, e.ino);
            }
        }
        // reachable inodes: link counts and bitmap
        for (reached.items) |ino| {
            const inode = try img.readInode(ino);
            rep.inodes_used += 1;
            if (inode.isDir()) rep.dirs += 1 else if (inode.isReg()) rep.files += 1;
            if (inode.links != ino_refs[ino])
                try rep.problems.append(arena, try std.fmt.allocPrint(arena, "inode {d}: link count {d}, but {d} directory entries point to it", .{ ino, inode.links, ino_refs[ino] }));
            if (!(try img.getBit(sb.inode_bitmap_start, ino - 1)))
                try rep.problems.append(arena, try std.fmt.allocPrint(arena, "inode {d}: in use but free in the inode bitmap", .{ino}));
        }
        // the inode bitmap against what was reached
        var free_inodes: u32 = 0;
        var n: u32 = 1;
        while (n <= sb.inode_count) : (n += 1) {
            const marked = try img.getBit(sb.inode_bitmap_start, n - 1);
            if (!marked) free_inodes += 1;
            if (marked and !seen_dir[n])
                try rep.problems.append(arena, try std.fmt.allocPrint(arena, "inode {d}: marked in use but no directory entry reaches it (leaked)", .{n}));
        }
        if (free_inodes != sb.free_inodes)
            try rep.problems.append(arena, try std.fmt.allocPrint(arena, "superblock: free_inodes is {d}, the bitmap has {d} free", .{ sb.free_inodes, free_inodes }));
        // the block bitmap against ownership
        var free_blocks: u32 = 0;
        var blk: u32 = 0;
        while (blk < sb.total_blocks) : (blk += 1) {
            const marked = try img.getBit(sb.block_bitmap_start, blk);
            const meta = blk < sb.data_start;
            if (!marked) free_blocks += 1;
            if (!meta and blk_owner[blk] != 0 and !marked)
                try rep.problems.append(arena, try std.fmt.allocPrint(arena, "block {d}: used by inode {d} but free in the block bitmap", .{ blk, blk_owner[blk] }));
            if (!meta and blk_owner[blk] == 0 and marked)
                try rep.problems.append(arena, try std.fmt.allocPrint(arena, "block {d}: marked in use but no inode owns it (leaked)", .{blk}));
            if (meta and !marked)
                try rep.problems.append(arena, try std.fmt.allocPrint(arena, "block {d}: metadata block marked free", .{blk}));
            if (marked) rep.blocks_used += 1;
        }
        if (free_blocks != sb.free_blocks)
            try rep.problems.append(arena, try std.fmt.allocPrint(arena, "superblock: free_blocks is {d}, the bitmap has {d} free", .{ sb.free_blocks, free_blocks }));
        return rep;
    }

    fn checkBlocks(img: *Image, arena: std.mem.Allocator, rep: *Report, ino: u32, inode: Inode, owner: []u32) Error!void {
        const sb = img.sb;
        var count: u32 = 0;
        const claim = struct {
            fn f(r: *Report, a: std.mem.Allocator, s: Super, own: []u32, who: u32, b: u32) !bool {
                if (b < s.data_start or b >= s.total_blocks) {
                    try r.problems.append(a, try std.fmt.allocPrint(a, "inode {d}: block {d} is outside the data area {d}..{d}", .{ who, b, s.data_start, s.total_blocks - 1 }));
                    return false;
                }
                if (own[b] != 0) {
                    try r.problems.append(a, try std.fmt.allocPrint(a, "block {d}: claimed by inode {d} and inode {d}", .{ b, own[b], who }));
                    return false;
                }
                own[b] = who;
                return true;
            }
        }.f;
        for (inode.direct) |d| if (d != 0 and try claim(rep, arena, sb, owner, ino, d)) {
            count += 1;
        };
        if (inode.indirect != 0 and try claim(rep, arena, sb, owner, ino, inode.indirect)) {
            var tbl: [block_size]u8 = undefined;
            try img.readBlock(inode.indirect, &tbl);
            for (0..ptrs_per_block) |k| {
                const b = r32(&tbl, 4 * k);
                if (b != 0 and try claim(rep, arena, sb, owner, ino, b)) count += 1;
            }
        }
        // size against the blocks (a file may have holes: the size can only be too big for the blocks if a hole is at the end)
        const needed = divCeil(inode.size, block_size);
        if (count > needed)
            try rep.problems.append(arena, try std.fmt.allocPrint(arena, "inode {d}: {d} data blocks for a size of {d} bytes (needs {d})", .{ ino, count, inode.size, needed }));
    }
};

test "format, put, get, remove on an image in a temporary file" {
    const gpa = std.testing.allocator;
    const path: [:0]const u8 = ".zig-cache/tfs-test.img";
    const fd = try sys.open(path, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true }, 0o600);
    defer {
        sys.close(fd);
        sys.unlink(path) catch {};
    }
    try sys.ftruncate(fd, 256 * block_size);
    var img = try Image.format(fd, 256, 64, 1700000000);
    try img.mkdir(gpa, "/docs", 1);
    try img.put(gpa, "/docs/a.txt", "hello tfs\n", 2);
    const back = try img.get(gpa, "/docs/a.txt");
    defer gpa.free(back);
    try std.testing.expectEqualStrings("hello tfs\n", back);
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    var rep = try img.fsck(arena_state.allocator());
    try std.testing.expectEqual(@as(usize, 0), rep.problems.items.len);
    try std.testing.expectEqual(@as(u32, 1), rep.files);
    try img.remove(gpa, "/docs/a.txt", 3);
    try img.remove(gpa, "/docs", 4);
    rep = try img.fsck(arena_state.allocator());
    try std.testing.expectEqual(@as(usize, 0), rep.problems.items.len);
    try std.testing.expectEqual(@as(u32, 1), rep.dirs);
}
