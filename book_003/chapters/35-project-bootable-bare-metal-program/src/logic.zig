//! The parts of the kernel that are pure computation, kept apart so that they run (and are unit-tested) on the host.

/// One entry of the Multiboot memory map (Multiboot specification 0.6.96, section 3.3).  `size` is the size of the rest of the
/// entry; the next entry starts `size + 4` bytes after this one.  The entries are packed, so they are read from bytes.
pub const MmapEntry = struct { base: u64, len: u64, kind: u32 };

pub const Summary = struct { usable_kib: u64, regions: u32 };

fn rd32(b: []const u8, off: usize) u32 {
    return @as(u32, b[off]) | @as(u32, b[off + 1]) << 8 | @as(u32, b[off + 2]) << 16 | @as(u32, b[off + 3]) << 24;
}
fn rd64(b: []const u8, off: usize) u64 {
    return @as(u64, rd32(b, off)) | @as(u64, rd32(b, off + 4)) << 32;
}

/// Walk the map; entry type 1 is usable RAM.  `count_reserved` is the fault of the control kernel `bm-count_reserved`.
pub fn summarize(map: []const u8, count_reserved: bool) Summary {
    var off: usize = 0;
    var s = Summary{ .usable_kib = 0, .regions = 0 };
    while (off + 24 <= map.len) {
        const size = rd32(map, off);
        const e = MmapEntry{ .base = rd64(map, off + 4), .len = rd64(map, off + 12), .kind = rd32(map, off + 20) };
        if (e.kind == 1 or count_reserved) s.usable_kib += e.len / 1024;
        s.regions += 1;
        off += size + 4;
    }
    return s;
}

/// Is [start, start + len) inside one usable region?  (The memory test must not touch anything else.)
pub fn usable_range(map: []const u8, start: u64, len: u64) bool {
    var off: usize = 0;
    while (off + 24 <= map.len) {
        const size = rd32(map, off);
        const base = rd64(map, off + 4);
        const l = rd64(map, off + 12);
        const kind = rd32(map, off + 20);
        if (kind == 1 and start >= base and start + len <= base + l) return true;
        off += size + 4;
    }
    return false;
}

/// 32-bit paging without PAE: a linear address is 10 bits of directory index, 10 bits of table index, 12 bits of offset.
pub fn dir_index(addr: u32) u32 {
    return addr >> 22;
}
pub fn table_index(addr: u32) u32 {
    return (addr >> 12) & 0x3FF;
}
pub fn page_offset(addr: u32) u32 {
    return addr & 0xFFF;
}

const std = @import("std");

fn entry_bytes(buf: []u8, base: u64, len: u64, kind: u32) void {
    std.mem.writeInt(u32, buf[0..4], 20, .little);
    std.mem.writeInt(u64, buf[4..12], base, .little);
    std.mem.writeInt(u64, buf[12..20], len, .little);
    std.mem.writeInt(u32, buf[20..24], kind, .little);
}

test "summarize adds only usable entries" {
    var map: [72]u8 = undefined;
    entry_bytes(map[0..24], 0, 0x9FC00, 1);
    entry_bytes(map[24..48], 0x9FC00, 0x60400, 2);
    entry_bytes(map[48..72], 0x100000, 63 * 1024 * 1024, 1);
    const s = summarize(&map, false);
    try std.testing.expectEqual(@as(u32, 3), s.regions);
    try std.testing.expectEqual(@as(u64, 639 + 63 * 1024), s.usable_kib);
    try std.testing.expectEqual(@as(u64, 639 + 385 + 63 * 1024), summarize(&map, true).usable_kib);
}

test "usable_range needs one usable region around the whole range" {
    var map: [48]u8 = undefined;
    entry_bytes(map[0..24], 0x100000, 0x400000, 1);
    entry_bytes(map[24..48], 0x500000, 0x1000, 2);
    try std.testing.expect(usable_range(&map, 0x200000, 0x100000));
    try std.testing.expect(!usable_range(&map, 0x4FF000, 0x2000)); // runs into the reserved entry
}

test "linear address splitting" {
    try std.testing.expectEqual(@as(u32, 2), dir_index(0x00800000));
    try std.testing.expectEqual(@as(u32, 0), table_index(0x00800000));
    try std.testing.expectEqual(@as(u32, 0x123), page_offset(0x00800123));
    try std.testing.expectEqual(@as(u32, 1023), table_index(0x00BFF000));
}
