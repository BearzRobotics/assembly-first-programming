//! Exercise 4: should the loader copy a segment to this physical address? The loader's own memory (below 1 MiB: the page
//! tables, the memory-map table, the command line, the loader, the kernel FILE at 0x20000, the stack) must never be overwritten,
//! and the page tables only map the first 1 GiB, so a segment must lie wholly in [1 MiB, 1 GiB).
const std = @import("std");

pub const low_limit: u64 = 0x10_0000; // 1 MiB
pub const high_limit: u64 = 0x4000_0000; // 1 GiB

pub fn segmentOk(paddr: u64, memsz: u64) bool {
    if (paddr < low_limit) return false;
    const end = std.math.add(u64, paddr, memsz) catch return false; // a wrap-around is a bad segment too
    return end <= high_limit;
}

test "the kernel's real segments are fine" {
    try std.testing.expect(segmentOk(0x100000, 0x3330));
    try std.testing.expect(segmentOk(0x103000, 816));
}

test "segments over the loader are refused" {
    try std.testing.expect(!segmentOk(0x8000, 100)); // on top of the loader
    try std.testing.expect(!segmentOk(0x20000, 100)); // on top of the kernel file itself
    try std.testing.expect(!segmentOk(0, 1));
}

test "segments beyond the mapped memory are refused" {
    try std.testing.expect(!segmentOk(0x3FFF_F000, 0x2000));
    try std.testing.expect(segmentOk(0x3FFF_F000, 0x1000));
    try std.testing.expect(!segmentOk(0xFFFF_FFFF_FFFF_F000, 0x2000)); // wraps around
}
