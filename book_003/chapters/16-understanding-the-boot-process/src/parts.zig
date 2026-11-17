//! Reading the two partition-table formats a PC firmware understands, from a byte slice (so the code can be tested without a
//! disk): the classic MBR table (sector 0) and the GPT (sector 1 is the header, sector 2 onward the entries).
const std = @import("std");

pub const sector = 512;

pub const MbrPartition = struct {
    index: u8, // 1..4
    boot: bool, // the "active" flag (0x80): old BIOS boot code looks for it
    kind: u8, // partition type byte: 0x83 Linux, 0xEE "protective" GPT, 0xEF EFI system ...
    first_lba: u32,
    sectors: u32,
};

pub const Mbr = struct {
    signature_ok: bool, // bytes 510, 511 are 55 AA
    disk_id: u32,
    parts: [4]?MbrPartition,
};

pub fn parseMbr(s0: *const [sector]u8) Mbr {
    var m = Mbr{
        .signature_ok = s0[510] == 0x55 and s0[511] == 0xAA,
        .disk_id = std.mem.readInt(u32, s0[440..444], .little),
        .parts = .{ null, null, null, null },
    };
    for (&m.parts, 0..) |*slot, i| {
        const e = s0[446 + 16 * i ..][0..16];
        const kind = e[4];
        if (kind == 0) continue;
        slot.* = .{
            .index = @intCast(i + 1),
            .boot = e[0] == 0x80,
            .kind = kind,
            .first_lba = std.mem.readInt(u32, e[8..12], .little),
            .sectors = std.mem.readInt(u32, e[12..16], .little),
        };
    }
    return m;
}

pub const GptHeader = struct {
    revision: u32,
    header_size: u32,
    my_lba: u64,
    backup_lba: u64,
    first_usable: u64,
    last_usable: u64,
    disk_guid: [16]u8,
    entries_lba: u64,
    entry_count: u32,
    entry_size: u32,
};

pub fn parseGptHeader(s1: *const [sector]u8) error{NoGptSignature}!GptHeader {
    if (!std.mem.eql(u8, s1[0..8], "EFI PART")) return error.NoGptSignature;
    const r = std.mem.readInt;
    return .{
        .revision = r(u32, s1[8..12], .little),
        .header_size = r(u32, s1[12..16], .little),
        .my_lba = r(u64, s1[24..32], .little),
        .backup_lba = r(u64, s1[32..40], .little),
        .first_usable = r(u64, s1[40..48], .little),
        .last_usable = r(u64, s1[48..56], .little),
        .disk_guid = s1[56..72].*,
        .entries_lba = r(u64, s1[72..80], .little),
        .entry_count = r(u32, s1[80..84], .little),
        .entry_size = r(u32, s1[84..88], .little),
    };
}

pub const GptEntry = struct {
    type_guid: [16]u8,
    unique_guid: [16]u8,
    first_lba: u64,
    last_lba: u64,
    name: [36]u8, // the UTF-16 name, narrowed to ASCII (this tool only shows ASCII names)
    name_len: usize,
};

/// The entry at `bytes` (at least 128 long), or null when its type GUID is all zero (an unused slot).
pub fn parseGptEntry(bytes: []const u8) ?GptEntry {
    if (std.mem.allEqual(u8, bytes[0..16], 0)) return null;
    var e = GptEntry{
        .type_guid = bytes[0..16].*,
        .unique_guid = bytes[16..32].*,
        .first_lba = std.mem.readInt(u64, bytes[32..40], .little),
        .last_lba = std.mem.readInt(u64, bytes[40..48], .little),
        .name = undefined,
        .name_len = 0,
    };
    for (0..36) |i| {
        const c = std.mem.readInt(u16, bytes[56 + 2 * i ..][0..2], .little);
        if (c == 0) break;
        e.name[i] = if (c < 128) @intCast(c) else '?';
        e.name_len += 1;
    }
    return e;
}

/// A GUID in its text form. The first three fields are stored little-endian on disk; the rest are plain bytes.
pub fn fmtGuid(g: [16]u8, out: *[36]u8) []const u8 {
    const hex = "0123456789abcdef";
    const order = [16]u8{ 3, 2, 1, 0, 5, 4, 7, 6, 8, 9, 10, 11, 12, 13, 14, 15 };
    var n: usize = 0;
    for (order, 0..) |src, k| {
        if (k == 4 or k == 6 or k == 8 or k == 10) {
            out[n] = '-';
            n += 1;
        }
        out[n] = hex[g[src] >> 4];
        out[n + 1] = hex[g[src] & 15];
        n += 2;
    }
    return out[0..n];
}

test "parseMbr reads a synthetic table" {
    var s: [sector]u8 = @splat(0);
    s[510] = 0x55;
    s[511] = 0xAA;
    std.mem.writeInt(u32, s[440..444], 0xDEADBEEF, .little);
    s[446] = 0x80;
    s[446 + 4] = 0x83;
    std.mem.writeInt(u32, s[446 + 8 ..][0..4], 2048, .little);
    std.mem.writeInt(u32, s[446 + 12 ..][0..4], 4096, .little);
    const m = parseMbr(&s);
    try std.testing.expect(m.signature_ok);
    try std.testing.expectEqual(@as(u32, 0xDEADBEEF), m.disk_id);
    try std.testing.expect(m.parts[1] == null);
    const p = m.parts[0].?;
    try std.testing.expect(p.boot);
    try std.testing.expectEqual(@as(u8, 0x83), p.kind);
    try std.testing.expectEqual(@as(u32, 2048), p.first_lba);
    try std.testing.expectEqual(@as(u32, 4096), p.sectors);
}

test "a sector without 55 AA is reported" {
    const s: [sector]u8 = @splat(0);
    try std.testing.expect(!parseMbr(&s).signature_ok);
}

test "GPT header needs its signature" {
    var s: [sector]u8 = @splat(0);
    try std.testing.expectError(error.NoGptSignature, parseGptHeader(&s));
    @memcpy(s[0..8], "EFI PART");
    std.mem.writeInt(u32, s[80..84], 128, .little);
    const h = try parseGptHeader(&s);
    try std.testing.expectEqual(@as(u32, 128), h.entry_count);
}

test "GUID text form swaps the first three fields" {
    const g = [16]u8{ 0x28, 0x73, 0x2A, 0xC1, 0x1F, 0xF8, 0xD2, 0x11, 0xBA, 0x4B, 0x00, 0xA0, 0xC9, 0x3E, 0xC9, 0x3B };
    var buf: [36]u8 = undefined;
    try std.testing.expectEqualStrings("c12a7328-f81f-11d2-ba4b-00a0c93ec93b", fmtGuid(g, &buf)); // the EFI System Partition type
}

test "an all-zero entry is unused" {
    const z: [128]u8 = @splat(0);
    try std.testing.expect(parseGptEntry(&z) == null);
}
