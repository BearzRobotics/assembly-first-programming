//! imgtool: the reference solution of Project 3. Inspect a disk image: its partition table, the file system in it, and (for FAT12,
//! FAT16 and FAT32) its directories and files.
//!
//!     imgtool [-p N] parts|identify|ls|tree|cat|extract IMAGE [ARGS]
//!
//! Chapter 11's `blk` (a device as an array of sectors) and `part` (MBR and GPT) are used as libraries; the FAT reader is new.
//! The image is only ever read. Zig 0.17.1, raw system calls through Chapter 10's `sys`.
const std = @import("std");
const sys = @import("sys");
const blk = @import("blk");
const part = @import("part");
const linux = std.os.linux;
const bugs = @import("bugs"); // build options that put a classic bug back, for the controls of `make test` (see build.zig)

// ---- output -------------------------------------------------------------------------------------------------------

var out_buf: std.ArrayList(u8) = .empty;
const gpa = std.heap.page_allocator;

fn say(comptime fmt: []const u8, args: anytype) void {
    var b: [1024]u8 = undefined;
    out_buf.appendSlice(gpa, std.fmt.bufPrint(&b, fmt, args) catch b[0..]) catch fail(1);
}

fn flush() void {
    sys.writeAll(1, out_buf.items) catch fail(1);
    out_buf.clearRetainingCapacity();
}

fn eprint(comptime fmt: []const u8, args: anytype) void {
    var b: [1024]u8 = undefined;
    const s = std.fmt.bufPrint(&b, fmt, args) catch b[0..];
    _ = linux.write(2, s.ptr, s.len);
}

fn fail(status: u8) noreturn {
    linux.exit_group(status);
}

fn die(comptime fmt: []const u8, args: anytype) noreturn {
    flush();
    eprint("imgtool: " ++ fmt ++ "\n", args);
    fail(1);
}

fn usage() noreturn {
    eprint("usage: imgtool [-p N] parts|identify|ls|tree|cat|extract IMAGE [ARGS]\n", .{});
    fail(2);
}

// ---- the image, and the part of it we are looking at ----------------------------------------------------------------------

const Image = struct {
    dev: blk.Dev,
    base: u64 = 0, // the first sector of the file system (0: the image is the file system)
    sectors: u64, // its length in sectors

    fn read(im: *const Image, off: u64, buf: []u8) !void {
        if (off + buf.len > im.sectors * 512) return error.EINVAL;
        try sys.preadAll(im.dev.fd, buf, im.base * 512 + off);
    }
};

// ---- partition tables ---------------------------------------------------------------------------------------------

const Scheme = enum { none, mbr, gpt };
const Table = struct { scheme: Scheme, parts: std.ArrayList(part.Part) };

/// Does sector 0 look like the boot sector of a FAT file system? (Its BPB: the fields no MBR has.)
fn looksLikeFatBoot(s: *const [512]u8) bool {
    const bps = std.mem.readInt(u16, s[11..13], .little);
    const spc = s[13];
    const reserved = std.mem.readInt(u16, s[14..16], .little);
    return bps == 512 and spc != 0 and std.math.isPowerOfTwo(spc) and reserved >= 1 and s[16] >= 1 and s[16] <= 2;
}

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

fn cmdParts(dev: *blk.Dev) !void {
    const t = try readTable(dev);
    say("scheme: {s}\n", .{@tagName(t.scheme)});
    for (t.parts.items) |p| {
        if (t.scheme == .gpt) {
            var g: [36]u8 = undefined;
            part.guidString(p.type_guid, &g);
            say("{d:>2} start={d} sectors={d} type={s} name={s}\n", .{ p.index, p.first, p.sectors, g, p.name[0..p.name_len] });
        } else {
            say("{d:>2} start={d} sectors={d} type=0x{x:0>2}\n", .{ p.index, p.first, p.sectors, p.mbr_type });
        }
    }
}

// ---- FAT ----------------------------------------------------------------------------------------------------------

const Fat = struct {
    im: *const Image,
    kind: u8, // 12, 16 or 32
    spc: u32,
    reserved: u32,
    nfats: u32,
    root_entries: u32,
    fatsz: u32,
    clusters: u32,
    root_start: u64, // byte offset of the fixed root directory (FAT12/16)
    data_start: u64, // byte offset of cluster 2
    root_cluster: u32, // FAT32
    label: [11]u8,
    table: []u8, // the first copy of the FAT

    fn csize(f: *const Fat) u64 {
        return @as(u64, f.spc) * 512;
    }

    /// Parse the boot sector; null if this is not a FAT file system we can read (a BPB that makes no sense, 512-byte sectors only).
    fn open(im: *const Image) !?Fat {
        var bs: [512]u8 = undefined;
        im.read(0, &bs) catch return null;
        if (!looksLikeFatBoot(&bs) or bs[510] != 0x55 or bs[511] != 0xaa) return null;
        const reserved = std.mem.readInt(u16, bs[14..16], .little);
        const nfats: u32 = bs[16];
        const root_entries = std.mem.readInt(u16, bs[17..19], .little);
        const total16 = std.mem.readInt(u16, bs[19..21], .little);
        const fatsz16 = std.mem.readInt(u16, bs[22..24], .little);
        const total32 = std.mem.readInt(u32, bs[32..36], .little);
        const fatsz32 = std.mem.readInt(u32, bs[36..40], .little);
        const total: u64 = if (total16 != 0) total16 else total32;
        const fatsz: u32 = if (fatsz16 != 0) fatsz16 else fatsz32;
        const spc: u32 = bs[13];
        if (total == 0 or fatsz == 0 or total > im.sectors) return null;
        const root_sectors: u64 = (@as(u64, root_entries) * 32 + 511) / 512;
        const data_sector: u64 = reserved + @as(u64, nfats) * fatsz + root_sectors;
        if (data_sector >= total) return null;
        const clusters: u32 = @intCast((total - data_sector) / spc);
        if (clusters == 0) return null;
        const kind: u8 = if (clusters < 4085) 12 else if (clusters < 65525) 16 else 32;
        var f: Fat = .{
            .im = im,
            .kind = kind,
            .spc = spc,
            .reserved = reserved,
            .nfats = nfats,
            .root_entries = root_entries,
            .fatsz = fatsz,
            .clusters = clusters,
            .root_start = (@as(u64, reserved) + @as(u64, nfats) * fatsz) * 512,
            .data_start = data_sector * 512,
            .root_cluster = if (kind == 32) std.mem.readInt(u32, bs[44..48], .little) else 0,
            .label = bs[if (kind == 32) 71 else 43 ..][0..11].*,
            .table = &.{},
        };
        f.table = try gpa.alloc(u8, @as(u64, fatsz) * 512);
        try im.read(@as(u64, reserved) * 512, f.table);
        return f;
    }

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

    /// Call `sink` with the bytes of a chain, cluster by cluster, at most `limit` bytes in all.
    fn stream(f: *const Fat, first: u32, limit: u64, ctx: anytype, comptime sink: fn (@TypeOf(ctx), []const u8) anyerror!void) !void {
        var left = limit;
        var c = first;
        var steps: u32 = 0;
        const buf = try gpa.alloc(u8, f.csize());
        defer gpa.free(buf);
        while (left > 0) {
            if (c < 2 or c >= f.clusters + 2) return error.CorruptChain;
            try f.im.read(f.clusterOffset(c), buf);
            const n: usize = @intCast(@min(left, buf.len));
            try sink(ctx, buf[0..n]);
            left -= n;
            // (the control `contiguous` assumes a file's clusters follow each other: no FAT lookup)
            c = (if (bugs.contiguous) @as(?u32, c + 1) else try f.next(c)) orelse {
                if (left > 0) return error.CorruptChain; // the chain ended before the file did
                break;
            };
            steps += 1;
            if (steps > f.clusters) return error.CorruptChain; // a loop
        }
    }
};

const Entry = struct { name: []u8, is_dir: bool, size: u32, cluster: u32 };
const Dir = union(enum) { root, cluster: u32 };

fn lfnChecksum(short: *const [11]u8) u8 {
    var s: u8 = 0;
    for (short) |c| s = ((s >> 1) | ((s & 1) << 7)) +% c;
    return s;
}

/// UTF-16 (little endian code units) to UTF-8, surrogate pairs included; an unpaired surrogate becomes U+FFFD.
fn utf16ToUtf8(units: []const u16, out: *std.ArrayList(u8)) !void {
    var i: usize = 0;
    while (i < units.len) : (i += 1) {
        var cp: u21 = units[i];
        if (cp >= 0xd800 and cp < 0xdc00 and i + 1 < units.len and units[i + 1] >= 0xdc00 and units[i + 1] < 0xe000) {
            cp = 0x10000 + ((cp - 0xd800) << 10) + (units[i + 1] - 0xdc00);
            i += 1;
        } else if (cp >= 0xd800 and cp < 0xe000) {
            cp = 0xfffd;
        }
        var b: [4]u8 = undefined;
        const n = try std.unicode.utf8Encode(cp, &b);
        try out.appendSlice(gpa, b[0..n]);
    }
}

/// The entries of one directory, in no particular order. Deleted entries, the volume label, `.` and `..` are left out.
fn listDir(f: *const Fat, dir: Dir) ![]Entry {
    var raw: std.ArrayList(u8) = .empty;
    switch (dir) {
        .root => if (f.kind == 32) {
            try collectChain(f, f.root_cluster, &raw);
        } else {
            try raw.resize(gpa, f.root_entries * 32);
            try f.im.read(f.root_start, raw.items);
        },
        .cluster => |c| try collectChain(f, c, &raw),
    }
    var out: std.ArrayList(Entry) = .empty;
    var lfn: [20 * 13]u16 = undefined;
    var expect: u8 = 0; // the order number of the next long-name entry we expect (0: none pending)
    var seen_checksum: u8 = 0;
    var total: u8 = 0;
    var i: usize = 0;
    while (i + 32 <= raw.items.len) : (i += 32) {
        const e = raw.items[i..][0..32];
        if (e[0] == 0x00) break;
        if (e[0] == 0xe5) { // a deleted entry (the control `deleted` lists the short ones)
            expect = 0;
            if (!bugs.show_deleted or e[11] & 0x3f == 0x0f) continue;
        }
        if (e[11] & 0x3f == 0x0f) { // a long-name entry
            const ord = e[0];
            if (ord & 0x40 != 0) {
                total = ord & 0x3f;
                if (total == 0 or total > 20) {
                    expect = 0;
                    continue;
                }
                expect = total;
                seen_checksum = e[13];
            }
            if (expect == 0 or ord & 0x3f != expect or e[13] != seen_checksum) {
                expect = 0;
                continue;
            }
            const base = (@as(usize, expect) - 1) * 13;
            const spots = [_]usize{ 1, 3, 5, 7, 9, 14, 16, 18, 20, 22, 24, 28, 30 };
            for (spots, 0..) |o, k| lfn[base + k] = std.mem.readInt(u16, e[o..][0..2], .little);
            expect -= 1;
            continue;
        }
        const attr = e[11];
        if (attr & 0x08 != 0) { // the volume label
            expect = 0;
            continue;
        }
        if (e[0] == '.') { // "." and ".."
            expect = 0;
            continue;
        }
        var name: std.ArrayList(u8) = .empty;
        if (total > 0 and expect == 0 and lfnChecksum(e[0..11]) == seen_checksum) {
            var n: usize = 0;
            const max = @as(usize, total) * 13;
            while (n < max and lfn[n] != 0 and lfn[n] != 0xffff) n += 1;
            try utf16ToUtf8(lfn[0..n], &name);
        } else {
            var base = e[0..8].*;
            if (base[0] == 0x05) base[0] = 0xe5;
            if (base[0] == 0xe5 and bugs.show_deleted) base[0] = '_';
            try name.appendSlice(gpa, std.mem.trimEnd(u8, &base, " "));
            const ext = std.mem.trimEnd(u8, e[8..11], " ");
            if (ext.len > 0) {
                try name.append(gpa, '.');
                try name.appendSlice(gpa, ext);
            }
        }
        expect = 0;
        total = 0;
        const hi: u32 = std.mem.readInt(u16, e[20..22], .little);
        const lo: u32 = std.mem.readInt(u16, e[26..28], .little);
        try out.append(gpa, .{
            .name = try name.toOwnedSlice(gpa),
            .is_dir = attr & 0x10 != 0,
            .size = std.mem.readInt(u32, e[28..32], .little),
            .cluster = if (f.kind == 32) (hi << 16) | lo else lo,
        });
    }
    return out.toOwnedSlice(gpa);
}

fn collectChain(f: *const Fat, first: u32, raw: *std.ArrayList(u8)) !void {
    var c = first;
    var steps: u32 = 0;
    while (true) {
        if (c < 2 or c >= f.clusters + 2) return error.CorruptChain;
        const at = raw.items.len;
        try raw.resize(gpa, at + f.csize());
        try f.im.read(f.clusterOffset(c), raw.items[at..]);
        c = (try f.next(c)) orelse return;
        steps += 1;
        if (steps > f.clusters) return error.CorruptChain;
    }
}

fn lessName(_: void, a: Entry, b: Entry) bool {
    return std.mem.lessThan(u8, a.name, b.name);
}

fn sortedDir(f: *const Fat, dir: Dir) ![]Entry {
    const list = try listDir(f, dir);
    std.mem.sort(Entry, list, {}, lessName);
    return list;
}

const Found = union(enum) { root, entry: Entry };

/// Walk a path from the root, matching names without regard to ASCII case. null: no such file or directory.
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

// ---- commands -----------------------------------------------------------------------------------------------------

fn cmdIdentify(im: *const Image) !bool {
    if (try Fat.open(im)) |f| {
        say("filesystem: FAT{d}\n", .{f.kind});
        say("label: {s}\n", .{std.mem.trimEnd(u8, &f.label, " ")});
        say("bytes per sector: 512\nsectors per cluster: {d}\nreserved sectors: {d}\nfats: {d}\n", .{ f.spc, f.reserved, f.nfats });
        say("sectors per fat: {d}\ndata clusters: {d}\n", .{ f.fatsz, f.clusters });
        return true;
    }
    var head: [4096]u8 = @splat(0);
    const n: usize = @intCast(@min(im.sectors * 512, head.len));
    try im.read(0, head[0..n]);
    if (n >= 1082 and std.mem.readInt(u16, head[1080..1082], .little) == 0xef53) {
        const sb = head[1024..];
        say("filesystem: ext2/3/4\nlabel: {s}\n", .{std.mem.sliceTo(sb[120..136], 0)});
        say("block size: {d}\nblocks: {d}\n", .{ @as(u32, 1024) << @intCast(std.mem.readInt(u32, sb[24..28], .little)), std.mem.readInt(u32, sb[4..8], .little) });
        return true;
    }
    say("filesystem: {s}\n", .{if (std.mem.allEqual(u8, head[0..n], 0)) "empty" else "unknown"});
    return false;
}

fn openFat(im: *const Image, image: []const u8) Fat {
    return (Fat.open(im) catch |e| die("{s}: {s}", .{ image, @errorName(e) })) orelse die("{s}: not a FAT file system", .{image});
}

fn cmdLs(f: *const Fat, path: []const u8) !void {
    const found = (try resolve(f, path)) orelse die("{s}: no such file or directory", .{path});
    const dir: Dir = switch (found) {
        .root => .root,
        .entry => |e| if (e.is_dir) .{ .cluster = e.cluster } else die("{s}: not a directory", .{path}),
    };
    for (try sortedDir(f, dir)) |e| say("{c} {d:>10} {s}\n", .{ @as(u8, if (e.is_dir) 'd' else '-'), if (e.is_dir) 0 else e.size, e.name });
}

fn walk(f: *const Fat, dir: Dir, depth: usize) anyerror!void {
    for (try sortedDir(f, dir)) |e| {
        for (0..depth) |_| say("  ", .{});
        say("{s}{s}\n", .{ e.name, if (e.is_dir) "/" else "" });
        if (e.is_dir) try walk(f, .{ .cluster = e.cluster }, depth + 1);
    }
}

fn cmdTree(f: *const Fat, path: []const u8) !void {
    const found = (try resolve(f, path)) orelse die("{s}: no such file or directory", .{path});
    switch (found) {
        .root => {
            say("/\n", .{});
            try walk(f, .root, 1);
        },
        .entry => |e| {
            if (!e.is_dir) die("{s}: not a directory", .{path});
            say("{s}/\n", .{e.name});
            try walk(f, .{ .cluster = e.cluster }, 1);
        },
    }
}

const FdCtx = struct { fd: sys.Fd };

fn toFd(ctx: FdCtx, bytes: []const u8) anyerror!void {
    try sys.writeAll(ctx.fd, bytes);
}

/// cat (dest == null: standard output) and extract: the bytes of a file, cluster by cluster.
fn cmdCopy(f: *const Fat, path: []const u8, dest: ?[:0]const u8) !void {
    const found = (try resolve(f, path)) orelse die("{s}: no such file or directory", .{path});
    const e = switch (found) {
        .root => die("{s}: is a directory", .{path}),
        .entry => |e| if (e.is_dir) die("{s}: is a directory", .{path}) else e,
    };
    var fd: sys.Fd = 1;
    if (dest) |d| fd = sys.open(d, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o644) catch |er| die("{s}: {s}", .{ d, @errorName(er) });
    defer if (dest != null) sys.close(fd);
    if (dest == null) flush();
    if (e.size > 0) try f.stream(e.cluster, e.size, FdCtx{ .fd = fd }, toFd);
}

pub fn main(init: std.process.Init) void {
    const arena = init.arena.allocator();
    const full = init.minimal.args.toSlice(arena) catch fail(1);
    var args = full[1..];
    var part_no: ?u32 = null;
    if (args.len >= 1 and (std.mem.eql(u8, args[0], "-p") or std.mem.eql(u8, args[0], "--part"))) {
        if (args.len < 2) usage();
        part_no = std.fmt.parseInt(u32, args[1], 10) catch usage();
        args = args[2..];
    }
    if (args.len < 2) usage();
    const cmd = args[0];
    const operands = args[1..];
    const want: struct { min: usize, max: usize } = if (std.mem.eql(u8, cmd, "parts") or std.mem.eql(u8, cmd, "identify"))
        .{ .min = 1, .max = 1 }
    else if (std.mem.eql(u8, cmd, "ls") or std.mem.eql(u8, cmd, "tree"))
        .{ .min = 1, .max = 2 }
    else if (std.mem.eql(u8, cmd, "cat"))
        .{ .min = 2, .max = 2 }
    else if (std.mem.eql(u8, cmd, "extract"))
        .{ .min = 3, .max = 3 }
    else
        usage();
    if (operands.len < want.min or operands.len > want.max) usage();
    if (std.mem.eql(u8, cmd, "parts") and part_no != null) usage();

    const image = operands[0];
    var dev = blk.Dev.open(image, false) catch |e| switch (e) {
        error.ENOENT => die("{s}: No such file or directory", .{image}),
        error.EACCES => die("{s}: Permission denied", .{image}),
        else => die("{s}: {s}", .{ image, @errorName(e) }),
    };
    defer dev.close();
    if (std.mem.eql(u8, cmd, "parts")) {
        cmdParts(&dev) catch |e| die("{s}: {s}", .{ image, @errorName(e) });
        flush();
        fail(0);
    }
    var im: Image = .{ .dev = dev, .sectors = dev.sectors };
    if (part_no) |n| {
        const t = readTable(&dev) catch |e| die("{s}: {s}", .{ image, @errorName(e) });
        const p = for (t.parts.items) |p| {
            if (p.index == n) break p;
        } else die("{s}: no partition {d}", .{ image, n });
        im.base = p.first;
        im.sectors = p.sectors;
    } else if ((readTable(&dev) catch part_none).scheme != .none) {
        im.sectors = 0; // a partitioned disk, no partition chosen: sector 0 is a table, not a file system
    }
    if (std.mem.eql(u8, cmd, "identify")) {
        const ok = if (im.sectors == 0) identifyNothing() else cmdIdentify(&im) catch |e| die("{s}: {s}", .{ image, @errorName(e) });
        flush();
        fail(if (ok) 0 else 1);
    }
    const f = openFat(&im, image);
    const path: []const u8 = if (operands.len > 1) operands[1] else "/";
    const result = if (std.mem.eql(u8, cmd, "ls")) cmdLs(&f, path) else if (std.mem.eql(u8, cmd, "tree")) cmdTree(&f, path) else if (std.mem.eql(u8, cmd, "cat")) cmdCopy(&f, path, null) else cmdCopy(&f, path, operands[2]);
    result catch |e| die("{s}: {s}", .{ image, switch (e) {
        error.CorruptChain => "the file system is damaged (a cluster chain is broken)",
        else => @errorName(e),
    } });
    flush();
    fail(0);
}

const part_none: Table = .{ .scheme = .none, .parts = .empty };

fn identifyNothing() bool {
    say("filesystem: unknown\n", .{});
    return false;
}

test "long-name checksum" {
    try std.testing.expectEqual(@as(u8, 212), lfnChecksum("LONGFI~1TXT"));
    try std.testing.expectEqual(@as(u8, 243), lfnChecksum("README  MD "));
}

test "utf-16 to utf-8, with a surrogate pair" {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);
    try utf16ToUtf8(&.{ 0x63, 0x61, 0x66, 0xe9, 0xd83d, 0xde00 }, &out);
    try std.testing.expectEqualStrings("caf\u{e9}\u{1f600}", out.items);
}

test "FAT12 entries are twelve bits" {
    var table = [_]u8{ 0xf8, 0xff, 0xff, 0x03, 0x40, 0x00, 0xff, 0x0f };
    var im: Image = undefined;
    const f: Fat = .{ .im = &im, .kind = 12, .spc = 1, .reserved = 1, .nfats = 1, .root_entries = 16, .fatsz = 1, .clusters = 100, .root_start = 0, .data_start = 0, .root_cluster = 0, .label = undefined, .table = &table };
    try std.testing.expectEqual(@as(u32, 0xff8), f.entry(0));
    try std.testing.expectEqual(@as(u32, 0xfff), f.entry(1));
    try std.testing.expectEqual(@as(u32, 0x003), f.entry(2));
    try std.testing.expectEqual(@as(u32, 0x004), f.entry(3));
    try std.testing.expect(f.isEnd(f.entry(4)));
}
