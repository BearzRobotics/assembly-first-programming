//! part.zig: the two partition-table formats of PCs, MBR (1983) and GPT (UEFI 2.x), parsed and built by hand.
//! References: UEFI Specification 2.11, section 5 (GPT and the protective MBR); the MBR layout is a de-facto standard.
const std = @import("std");
const blk = @import("blk");

pub const sector = blk.sector_size;
pub const Guid = [16]u8;

pub const gpt_entry_size = 128;
pub const gpt_entries = 128;
pub const gpt_array_sectors = gpt_entries * gpt_entry_size / sector; // 32

/// GUIDs are stored mixed-endian: the first three fields little-endian, the last two as written.
pub fn guid(comptime text: []const u8) Guid {
    comptime {
        var g: Guid = undefined;
        var hex: [32]u8 = undefined;
        var n: usize = 0;
        for (text) |c| {
            if (c == '-') continue;
            hex[n] = c;
            n += 1;
        }
        var b: [16]u8 = undefined;
        for (0..16) |i| b[i] = std.fmt.parseInt(u8, hex[2 * i ..][0..2], 16) catch unreachable;
        // text order -> on-disk order
        g[0] = b[3];
        g[1] = b[2];
        g[2] = b[1];
        g[3] = b[0];
        g[4] = b[5];
        g[5] = b[4];
        g[6] = b[7];
        g[7] = b[6];
        @memcpy(g[8..16], b[8..16]);
        return g;
    }
}

pub fn guidString(g: Guid, out: *[36]u8) void {
    const order = [16]u8{ 3, 2, 1, 0, 5, 4, 7, 6, 8, 9, 10, 11, 12, 13, 14, 15 };
    var pos: usize = 0;
    for (order, 0..) |o, i| {
        if (i == 4 or i == 6 or i == 8 or i == 10) {
            out[pos] = '-';
            pos += 1;
        }
        const hex = "0123456789ABCDEF";
        out[pos] = hex[g[o] >> 4];
        out[pos + 1] = hex[g[o] & 15];
        pos += 2;
    }
}

pub const type_efi = guid("C12A7328-F81F-11D2-BA4B-00A0C91E6D4F");
pub const type_linux = guid("0FC63DAF-8483-4772-8E79-3D69D8477DE4");
pub const type_msdata = guid("EBD0A0A2-B9E5-4433-87C0-68B6B72699C7");

pub fn typeName(g: Guid) []const u8 {
    if (std.mem.eql(u8, &g, &type_efi)) return "EFI System";
    if (std.mem.eql(u8, &g, &type_linux)) return "Linux filesystem";
    if (std.mem.eql(u8, &g, &type_msdata)) return "Microsoft basic data";
    return "unknown type";
}

pub fn mbrTypeName(t: u8) []const u8 {
    return switch (t) {
        0x00 => "empty",
        0x01 => "FAT12",
        0x04, 0x06, 0x0e => "FAT16",
        0x07 => "NTFS/exFAT",
        0x0b, 0x0c => "FAT32",
        0x82 => "Linux swap",
        0x83 => "Linux",
        0xee => "GPT protective",
        0xef => "EFI System",
        else => "other",
    };
}

pub const Kind = enum { mbr, gpt };

pub const Part = struct {
    index: u8, // 1-based position in the table
    first: u64,
    sectors: u64,
    mbr_type: u8 = 0,
    type_guid: Guid = @splat(0),
    unique_guid: Guid = @splat(0),
    name: [36]u8 = @splat(0), // GPT names are UTF-16; this book's images use ASCII
    name_len: u8 = 0,
    bootable: bool = false,
};

// ---- CHS (the 1983 addressing, still encoded in every MBR entry) ----------------------------------------------------

fn chs(lba: u64) [3]u8 {
    const spt = 63;
    const heads = 255;
    const c = lba / (spt * heads);
    if (c > 1023) return .{ 0xfe, 0xff, 0xff };
    const h = (lba / spt) % heads;
    const s = lba % spt + 1;
    return .{ @intCast(h), @intCast(s | ((c >> 2) & 0xc0)), @intCast(c & 0xff) };
}

pub fn putMbrEntry(sec: *[sector]u8, slot: usize, p: Part) void {
    const e = sec[446 + 16 * slot ..][0..16];
    e[0] = if (p.bootable) 0x80 else 0;
    e[1..4].* = chs(p.first);
    e[4] = p.mbr_type;
    e[5..8].* = chs(p.first + p.sectors - 1);
    std.mem.writeInt(u32, e[8..12], @intCast(p.first), .little);
    std.mem.writeInt(u32, e[12..16], @intCast(p.sectors), .little);
}

/// The protective MBR that a GPT disk carries in sector 0: one partition of type 0xEE covering the disk.
pub fn protectiveMbr(total_sectors: u64) [sector]u8 {
    var s: [sector]u8 = @splat(0);
    const covered = @min(total_sectors - 1, 0xffff_ffff);
    putMbrEntry(&s, 0, .{ .index = 1, .first = 1, .sectors = covered, .mbr_type = 0xee });
    s[510] = 0x55;
    s[511] = 0xaa;
    return s;
}

pub fn buildMbr(parts: []const Part) [sector]u8 {
    var s: [sector]u8 = @splat(0);
    for (parts, 0..) |p, i| putMbrEntry(&s, i, p);
    s[510] = 0x55;
    s[511] = 0xaa;
    return s;
}

pub const MbrError = error{ NoSignature, TooManyPartitions };

/// Parse the four entries of sector 0 (empty entries are skipped).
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
}

// ---- GPT -------------------------------------------------------------------------------------------------------------

pub const GptHeader = struct {
    revision: u32,
    header_size: u32,
    header_crc_ok: bool,
    my_lba: u64,
    alternate_lba: u64,
    first_usable: u64,
    last_usable: u64,
    disk_guid: Guid,
    entries_lba: u64,
    num_entries: u32,
    entry_size: u32,
    entries_crc: u32,
};

pub fn parseGptHeader(sec: *const [sector]u8) ?GptHeader {
    if (!std.mem.eql(u8, sec[0..8], "EFI PART")) return null;
    const size = std.mem.readInt(u32, sec[12..16], .little);
    if (size < 92 or size > sector) return null;
    var copy: [sector]u8 = sec.*;
    @memset(copy[16..20], 0); // the CRC is computed with its own field zeroed
    const crc = std.hash.Crc32.hash(copy[0..size]);
    return .{
        .revision = std.mem.readInt(u32, sec[8..12], .little),
        .header_size = size,
        .header_crc_ok = crc == std.mem.readInt(u32, sec[16..20], .little),
        .my_lba = std.mem.readInt(u64, sec[24..32], .little),
        .alternate_lba = std.mem.readInt(u64, sec[32..40], .little),
        .first_usable = std.mem.readInt(u64, sec[40..48], .little),
        .last_usable = std.mem.readInt(u64, sec[48..56], .little),
        .disk_guid = sec[56..72].*,
        .entries_lba = std.mem.readInt(u64, sec[72..80], .little),
        .num_entries = std.mem.readInt(u32, sec[80..84], .little),
        .entry_size = std.mem.readInt(u32, sec[84..88], .little),
        .entries_crc = std.mem.readInt(u32, sec[88..92], .little),
    };
}

/// The 16 KiB entry array and a header that describes it, for the primary (at LBA 1) or the backup (at the last LBA).
pub fn buildGptHeader(h: GptHeader, array_crc: u32) [sector]u8 {
    var s: [sector]u8 = @splat(0);
    @memcpy(s[0..8], "EFI PART");
    std.mem.writeInt(u32, s[8..12], 0x0001_0000, .little);
    std.mem.writeInt(u32, s[12..16], 92, .little);
    std.mem.writeInt(u64, s[24..32], h.my_lba, .little);
    std.mem.writeInt(u64, s[32..40], h.alternate_lba, .little);
    std.mem.writeInt(u64, s[40..48], h.first_usable, .little);
    std.mem.writeInt(u64, s[48..56], h.last_usable, .little);
    s[56..72].* = h.disk_guid;
    std.mem.writeInt(u64, s[72..80], h.entries_lba, .little);
    std.mem.writeInt(u32, s[80..84], gpt_entries, .little);
    std.mem.writeInt(u32, s[84..88], gpt_entry_size, .little);
    std.mem.writeInt(u32, s[88..92], array_crc, .little);
    std.mem.writeInt(u32, s[16..20], std.hash.Crc32.hash(s[0..92]), .little); // the CRC covers the header with this field zero
    return s;
}

pub fn putGptEntry(array: []u8, slot: usize, p: Part) void {
    const e = array[slot * gpt_entry_size ..][0..gpt_entry_size];
    e[0..16].* = p.type_guid;
    e[16..32].* = p.unique_guid;
    std.mem.writeInt(u64, e[32..40], p.first, .little);
    std.mem.writeInt(u64, e[40..48], p.first + p.sectors - 1, .little); // the last sector, inclusive
    std.mem.writeInt(u64, e[48..56], 0, .little);
    for (0..p.name_len) |i| std.mem.writeInt(u16, e[56 + 2 * i ..][0..2], p.name[i], .little);
}

/// Read entry `slot` of an entry array; null if the entry is unused (an all-zero type GUID).
pub fn getGptEntry(array: []const u8, slot: usize) ?Part {
    const e = array[slot * gpt_entry_size ..][0..gpt_entry_size];
    if (std.mem.allEqual(u8, e[0..16], 0)) return null;
    var p: Part = .{
        .index = @intCast(slot + 1),
        .first = std.mem.readInt(u64, e[32..40], .little),
        .sectors = std.mem.readInt(u64, e[40..48], .little) - std.mem.readInt(u64, e[32..40], .little) + 1,
        .type_guid = e[0..16].*,
        .unique_guid = e[16..32].*,
    };
    var n: u8 = 0;
    while (n < 36) : (n += 1) {
        const ch = std.mem.readInt(u16, e[56 + 2 * n ..][0..2], .little);
        if (ch == 0) break;
        p.name[n] = if (ch < 128) @intCast(ch) else '?';
    }
    p.name_len = n;
    return p;
}

/// Identify what is stored at the start of a partition from its first 4 KiB (a signature, never a guarantee).
pub fn detectFs(head: []const u8) []const u8 {
    if (std.mem.allEqual(u8, head, 0)) return "empty (all zero)";
    if (std.mem.eql(u8, head[0..4], "TFS1")) return "TFS1";
    if (head.len >= 1082 and std.mem.readInt(u16, head[1080..1082], .little) == 0xef53) return "ext2/3/4";
    if (std.mem.eql(u8, head[3..11], "NTFS    ")) return "NTFS";
    if (head[510] == 0x55 and head[511] == 0xaa) {
        if (std.mem.eql(u8, head[82..90], "FAT32   ")) return "FAT32";
        if (std.mem.eql(u8, head[54..62], "FAT16   ")) return "FAT16";
        if (std.mem.eql(u8, head[54..62], "FAT12   ")) return "FAT12";
    }
    return "unknown";
}

test "guid text and on-disk order" {
    var s: [36]u8 = undefined;
    guidString(type_efi, &s);
    try std.testing.expectEqualStrings("C12A7328-F81F-11D2-BA4B-00A0C91E6D4F", &s);
    try std.testing.expectEqual(@as(u8, 0x28), type_efi[0]); // the first field is stored little-endian
    try std.testing.expectEqual(@as(u8, 0xC1), type_efi[3]);
}

test "protective mbr covers the disk" {
    const s = protectiveMbr(20480);
    var p: [4]Part = undefined;
    try std.testing.expectEqual(@as(usize, 1), try parseMbr(&s, &p));
    try std.testing.expectEqual(@as(u8, 0xee), p[0].mbr_type);
    try std.testing.expectEqual(@as(u64, 20479), p[0].sectors);
}
