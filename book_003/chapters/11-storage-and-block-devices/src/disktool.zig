//! disktool: create and inspect disk images with an MBR or a GPT partition table.
//!   disktool create IMAGE TOTAL_MIB --gpt|--mbr [--seed N] SPEC...    SPEC = TYPE:MIB[:NAME]  (MIB may be "rest")
//!        GPT types: efi, linux, msdata        MBR types: fat16, fat32, linux
//!   disktool inspect IMAGE                      the table, both copies for GPT, and the file system each partition seems to hold
//!   disktool extract IMAGE N FILE               copy partition N out to a file       disktool inject IMAGE N FILE   copy a file in
//!   disktool fat IMAGE N                        the FAT boot sector (BPB) of partition N and the regions computed from it
//!   disktool blkinfo PATH                       size and sector sizes of a regular file or a block device
const std = @import("std");
const sys = @import("sys");
const blk = @import("blk");
const part = @import("part");
const linux = std.os.linux;

const mib_sectors = 2048; // 1 MiB: partitions start on MiB boundaries, as every tool of the last fifteen years does

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const arena = init.arena.allocator();
    var buf: [8192]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const argv = try init.minimal.args.toSlice(arena);
    if (argv.len < 3) {
        try out.print("usage: disktool create|inspect|extract|inject|blkinfo IMAGE ...\n", .{});
        return 2;
    }
    run(out, arena, argv[1], argv[2..]) catch |e| {
        out.flush() catch {};
        var ebuf: [256]u8 = undefined;
        var ew = std.Io.File.stderr().writer(io, &ebuf);
        try ew.interface.print("disktool {s}: {s}\n", .{ argv[1], @errorName(e) });
        try ew.interface.flush();
        return 2;
    };
    return 0;
}

fn run(out: *std.Io.Writer, arena: std.mem.Allocator, cmd: []const u8, a: []const [:0]const u8) !void {
    if (std.mem.eql(u8, cmd, "create")) return create(out, arena, a);
    if (std.mem.eql(u8, cmd, "inspect")) return inspect(out, arena, a[0]);
    if (std.mem.eql(u8, cmd, "extract")) return copyPartition(arena, a, .extract);
    if (std.mem.eql(u8, cmd, "inject")) return copyPartition(arena, a, .inject);
    if (std.mem.eql(u8, cmd, "blkinfo")) return blkinfo(out, a[0]);
    if (std.mem.eql(u8, cmd, "fat")) return fatinfo(out, arena, a);
    return error.BadArgument;
}

fn newGuid(rng: *std.Random.DefaultPrng) part.Guid {
    var g: part.Guid = undefined;
    rng.random().bytes(&g);
    g[7] = (g[7] & 0x0f) | 0x40; // version 4 (random): the high nibble of the 7th byte of the text form
    g[8] = (g[8] & 0x3f) | 0x80; // variant 10xx
    return g;
}

fn create(out: *std.Io.Writer, arena: std.mem.Allocator, a: []const [:0]const u8) !void {
    if (a.len < 3) return error.BadArgument;
    const path = a[0];
    const total_mib = try std.fmt.parseInt(u64, a[1], 10);
    const total: u64 = total_mib * mib_sectors;
    var kind: part.Kind = .gpt;
    var seed: u64 = 1;
    var specs: std.ArrayList([]const u8) = .empty;
    var i: usize = 2;
    while (i < a.len) : (i += 1) {
        if (std.mem.eql(u8, a[i], "--gpt")) kind = .gpt else if (std.mem.eql(u8, a[i], "--mbr")) kind = .mbr else if (std.mem.eql(u8, a[i], "--seed")) {
            i += 1;
            seed = try std.fmt.parseInt(u64, a[i], 10);
        } else try specs.append(arena, a[i]);
    }
    var rng = std.Random.DefaultPrng.init(seed);
    const fd = try sys.open(path, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o644);
    defer sys.close(fd);
    try sys.ftruncate(fd, total * part.sector); // sparse: nothing is stored until it is written
    var dev: blk.Dev = .{ .fd = fd, .sectors = total };

    const last_usable: u64 = if (kind == .gpt) total - 1 - 33 else total - 1;
    var next: u64 = mib_sectors; // the first partition starts at 1 MiB
    var parts: std.ArrayList(part.Part) = .empty;
    for (specs.items, 0..) |spec, n| {
        var it = std.mem.splitScalar(u8, spec, ':');
        const ty = it.next() orelse return error.BadArgument;
        const size_text = it.next() orelse return error.BadArgument;
        const name = it.next() orelse "";
        var sectors: u64 = undefined;
        if (std.mem.eql(u8, size_text, "rest")) {
            sectors = (last_usable + 1 - next) / mib_sectors * mib_sectors; // whole MiB up to the end
        } else sectors = (try std.fmt.parseInt(u64, size_text, 10)) * mib_sectors;
        if (next + sectors - 1 > last_usable) return error.NoSpace;
        var p: part.Part = .{ .index = @intCast(n + 1), .first = next, .sectors = sectors };
        if (kind == .gpt) {
            p.type_guid = if (std.mem.eql(u8, ty, "efi")) part.type_efi else if (std.mem.eql(u8, ty, "msdata")) part.type_msdata else part.type_linux;
            p.unique_guid = newGuid(&rng);
            p.name_len = @intCast(@min(name.len, 36));
            @memcpy(p.name[0..p.name_len], name[0..p.name_len]);
        } else p.mbr_type = if (std.mem.eql(u8, ty, "fat32")) 0x0c else if (std.mem.eql(u8, ty, "fat16")) 0x0e else 0x83;
        try parts.append(arena, p);
        next += sectors;
    }

    if (kind == .mbr) {
        if (parts.items.len > 4) return error.TooManyPartitions;
        const s = part.buildMbr(parts.items);
        try dev.write(0, &s);
    } else {
        const disk_guid = newGuid(&rng);
        const array = try arena.alloc(u8, part.gpt_entries * part.gpt_entry_size);
        @memset(array, 0);
        for (parts.items, 0..) |p, slot| part.putGptEntry(array, slot, p);
        const acrc = std.hash.Crc32.hash(array);
        const first_usable: u64 = 34;
        const prot = part.protectiveMbr(total);
        try dev.write(0, &prot);
        const primary = part.buildGptHeader(.{ .revision = 0x10000, .header_size = 92, .header_crc_ok = true, .my_lba = 1, .alternate_lba = total - 1, .first_usable = first_usable, .last_usable = last_usable, .disk_guid = disk_guid, .entries_lba = 2, .num_entries = 128, .entry_size = 128, .entries_crc = acrc }, acrc);
        const backup = part.buildGptHeader(.{ .revision = 0x10000, .header_size = 92, .header_crc_ok = true, .my_lba = total - 1, .alternate_lba = 1, .first_usable = first_usable, .last_usable = last_usable, .disk_guid = disk_guid, .entries_lba = total - 33, .num_entries = 128, .entry_size = 128, .entries_crc = acrc }, acrc);
        try dev.write(1, &primary);
        try dev.write(2, array);
        try dev.write(total - 33, array);
        try dev.write(total - 1, &backup);
    }
    try out.print("{s}: {d} MiB, {s}, {d} partition(s)\n", .{ path, total_mib, @tagName(kind), parts.items.len });
}

const Table = struct {
    kind: part.Kind,
    parts: []part.Part,
    notes: []const []const u8 = &.{},
};

/// Read the partition table of a disk (GPT if sector 0 is a protective MBR and the GPT header is valid).
fn readTable(arena: std.mem.Allocator, dev: *blk.Dev, out: ?*std.Io.Writer) !Table {
    var s0: [part.sector]u8 = undefined;
    try dev.read(0, &s0);
    var mbr: [4]part.Part = undefined;
    const n = part.parseMbr(&s0, &mbr) catch |e| {
        if (out) |o| try o.print("sector 0: no boot signature (bytes 510-511 are {x:0>2} {x:0>2}, not 55 aa)\n", .{ s0[510], s0[511] });
        return e;
    };
    if (out) |o| try o.print("sector 0: boot signature 55 aa\n", .{});
    const protective = n >= 1 and mbr[0].mbr_type == 0xee;
    if (!protective) {
        const list = try arena.dupe(part.Part, mbr[0..n]);
        return .{ .kind = .mbr, .parts = list };
    }
    if (out) |o| try o.print("sector 0 holds a protective MBR (type ee): this is a GPT disk\n", .{});
    var s1: [part.sector]u8 = undefined;
    try dev.read(1, &s1);
    const h = part.parseGptHeader(&s1) orelse return error.NoGptHeader;
    if (out) |o| {
        var g: [36]u8 = undefined;
        part.guidString(h.disk_guid, &g);
        try o.print("GPT header at LBA {d}: revision {x}, header crc {s}, disk GUID {s}\n", .{ h.my_lba, h.revision, if (h.header_crc_ok) "ok" else "BAD", g });
        try o.print("  usable LBAs {d}..{d}, {d} entries of {d} bytes at LBA {d}, backup header at LBA {d}\n", .{ h.first_usable, h.last_usable, h.num_entries, h.entry_size, h.entries_lba, h.alternate_lba });
    }
    if (h.entry_size != part.gpt_entry_size or h.num_entries > 1024) return error.BadGpt;
    const array = try arena.alloc(u8, h.num_entries * h.entry_size);
    try dev.read(h.entries_lba, array);
    const acrc = std.hash.Crc32.hash(array);
    if (out) |o| try o.print("  entry array crc {s}\n", .{if (acrc == h.entries_crc) "ok" else "BAD"});
    // the backup copy at the end of the disk
    var sb: [part.sector]u8 = undefined;
    try dev.read(h.alternate_lba, &sb);
    if (part.parseGptHeader(&sb)) |bh| {
        const barray = try arena.alloc(u8, bh.num_entries * bh.entry_size);
        try dev.read(bh.entries_lba, barray);
        const same = std.mem.eql(u8, array, barray);
        if (out) |o| try o.print("backup header at LBA {d}: crc {s}, entry array {s} the primary\n", .{ bh.my_lba, if (bh.header_crc_ok) "ok" else "BAD", if (same) "identical to" else "DIFFERENT FROM" });
    } else if (out) |o| try o.print("backup header at LBA {d}: not a GPT header\n", .{h.alternate_lba});
    var list: std.ArrayList(part.Part) = .empty;
    for (0..h.num_entries) |slot| if (part.getGptEntry(array, slot)) |p| try list.append(arena, p);
    return .{ .kind = .gpt, .parts = try list.toOwnedSlice(arena) };
}

fn inspect(out: *std.Io.Writer, arena: std.mem.Allocator, path: [:0]const u8) !void {
    var dev = try blk.Dev.open(path, false);
    defer dev.close();
    try out.print("{s}: {d} sectors of {d} bytes\n", .{ path, dev.sectors, part.sector });
    const t = try readTable(arena, &dev, out);
    try out.print("partition table: {s}\n", .{@tagName(t.kind)});
    try out.print(" #  {s:<22} {s:>9} {s:>9} {s:>8}  {s}\n", .{ "type", "first", "last", "KiB", "holds" });
    for (t.parts) |p| {
        var head: [4096]u8 = undefined;
        const n_sec: u64 = @min(p.sectors, head.len / part.sector);
        try dev.read(p.first, head[0 .. n_sec * part.sector]);
        const fs = part.detectFs(head[0 .. n_sec * part.sector]);
        const tname = if (t.kind == .gpt) part.typeName(p.type_guid) else part.mbrTypeName(p.mbr_type);
        try out.print("{d:>2}  {s:<22} {d:>9} {d:>9} {d:>8}  {s}", .{ p.index, tname, p.first, p.first + p.sectors - 1, p.sectors / 2, fs });
        if (p.name_len > 0) try out.print("  \"{s}\"", .{p.name[0..p.name_len]});
        try out.print("\n", .{});
    }
}

const Dir = enum { extract, inject };

fn copyPartition(arena: std.mem.Allocator, a: []const [:0]const u8, dir: Dir) !void {
    if (a.len != 3) return error.BadArgument;
    const n = try std.fmt.parseInt(u8, a[1], 10);
    var dev = try blk.Dev.open(a[0], dir == .inject);
    defer dev.close();
    const t = try readTable(arena, &dev, null);
    var chosen: ?part.Part = null;
    for (t.parts) |cand| {
        if (cand.index == n) chosen = cand;
    }
    const p = chosen orelse return error.NoSuchPartition;
    const chunk = 128; // sectors per request: 64 KiB
    var buf: [chunk * part.sector]u8 = undefined;
    if (dir == .extract) {
        const fd = try sys.open(a[2], .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o644);
        defer sys.close(fd);
        var done: u64 = 0;
        while (done < p.sectors) {
            const c: u64 = @min(chunk, p.sectors - done);
            try dev.read(p.first + done, buf[0 .. c * part.sector]);
            try sys.writeAll(fd, buf[0 .. c * part.sector]);
            done += c;
        }
    } else {
        const fd = try sys.open(a[2], .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0);
        defer sys.close(fd);
        const st = try sys.fstatx(fd);
        if (st.size > p.sectors * part.sector) return error.FileTooBig;
        var done: u64 = 0;
        while (done * part.sector < st.size) {
            @memset(&buf, 0);
            const want = @min(buf.len, st.size - done * part.sector);
            try sys.preadAll(fd, buf[0..want], done * part.sector);
            const c: u64 = (want + part.sector - 1) / part.sector;
            try dev.write(p.first + done, buf[0 .. c * part.sector]);
            done += c;
        }
    }
}

fn blkinfo(out: *std.Io.Writer, path: [:0]const u8) !void {
    const fd = sys.open(path, .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0) catch |e| {
        // a block device node usually belongs to group "disk": say what the node is even when it cannot be opened
        const st = try sys.statx(sys.cwd, path, true);
        try out.print("{s}: cannot open ({s}); the node is {s}, major {d} minor {d}, mode {o}\n", .{ path, @errorName(e), if (st.mode & linux.S.IFMT == linux.S.IFBLK) "a block device" else "not a block device", st.rdev_major, st.rdev_minor, st.mode & 0o7777 });
        return;
    };
    defer sys.close(fd);
    const st = try sys.fstatx(fd);
    const is_blk = st.mode & linux.S.IFMT == linux.S.IFBLK;
    try out.print("{s}: {s}\n", .{ path, if (is_blk) "block device" else if (st.mode & linux.S.IFMT == linux.S.IFREG) "regular file" else "other" });
    try out.print("  size: {d} bytes = {d} sectors of 512\n", .{ if (is_blk) (try blk.sizeInSectors(fd)) * 512 else st.size, try blk.sizeInSectors(fd) });
    if (is_blk) {
        var lss: c_int = 0;
        var pss: c_uint = 0;
        _ = try sys.ioctl(fd, blk.BLKSSZGET, @intFromPtr(&lss));
        _ = try sys.ioctl(fd, blk.BLKPBSZGET, @intFromPtr(&pss));
        try out.print("  logical sector {d} bytes, physical sector {d} bytes\n", .{ lss, pss });
    } else try out.print("  st_blksize (the preferred I/O size the file system suggests): {d}\n", .{st.blksize});
}

fn rd16(b: []const u8, off: usize) u16 {
    return std.mem.readInt(u16, b[off..][0..2], .little);
}
fn rd32(b: []const u8, off: usize) u32 {
    return std.mem.readInt(u32, b[off..][0..4], .little);
}

/// Read the BIOS Parameter Block of a FAT file system and work out where everything is. The FAT type is decided by the number
/// of clusters (Microsoft's FAT specification), NOT by the label "FAT16   " in the sector, which is only informative.
fn fatinfo(out: *std.Io.Writer, arena: std.mem.Allocator, a: []const [:0]const u8) !void {
    if (a.len != 2) return error.BadArgument;
    const n = try std.fmt.parseInt(u8, a[1], 10);
    var dev = try blk.Dev.open(a[0], false);
    defer dev.close();
    const t = try readTable(arena, &dev, null);
    var chosen: ?part.Part = null;
    for (t.parts) |cand| {
        if (cand.index == n) chosen = cand;
    }
    const p = chosen orelse return error.NoSuchPartition;
    var bs: [part.sector]u8 = undefined;
    try dev.read(p.first, &bs);
    if (bs[510] != 0x55 or bs[511] != 0xaa) return error.NotFat;
    const bps: u32 = rd16(&bs, 11);
    const spc: u32 = bs[13];
    const reserved: u32 = rd16(&bs, 14);
    const nfats: u32 = bs[16];
    const root_entries: u32 = rd16(&bs, 17);
    const total: u32 = if (rd16(&bs, 19) != 0) rd16(&bs, 19) else rd32(&bs, 32);
    const fat_size: u32 = if (rd16(&bs, 22) != 0) rd16(&bs, 22) else rd32(&bs, 36);
    if (bps == 0 or spc == 0) return error.NotFat;
    const root_sectors: u32 = (root_entries * 32 + bps - 1) / bps;
    const first_fat = reserved;
    const root_start = reserved + nfats * fat_size;
    const data_start = root_start + root_sectors;
    const clusters = (total - data_start) / spc;
    const kind: []const u8 = if (clusters < 4085) "FAT12" else if (clusters < 65525) "FAT16" else "FAT32";
    try out.print("OEM name            \"{s}\"\n", .{std.mem.trimEnd(u8, bs[3..11], " ")});
    try out.print("bytes per sector    {d}\nsectors per cluster {d}\nreserved sectors    {d}\nnumber of FATs      {d}\n", .{ bps, spc, reserved, nfats });
    try out.print("root dir entries    {d}\ntotal sectors       {d}\nsectors per FAT     {d}\n", .{ root_entries, total, fat_size });
    try out.print("first FAT at sector {d}\nroot directory at   {d}\ndata area at sector {d}\n", .{ first_fat, root_start, data_start });
    try out.print("data clusters       {d}\ntype by cluster count: {s}\n", .{ clusters, kind });
}
