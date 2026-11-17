//! Exercise 4: decode three BARs by hand, then check with the chapter's decoder.
const std = @import("std");
const pci = @import("pcidecode");

test "BAR a: an I/O BAR (raw 0xC001, after all ones 0xFFFFFF01)" {
    const b = pci.decodeBar(0xC001, 0xFFFF_FF01, 0, 0);
    try std.testing.expectEqual(pci.BarKind.io, b.kind);
    try std.testing.expectEqual(@as(u64, 0x100), b.size);
    try std.testing.expectEqual(@as(u64, 0xC000), b.base);
}
test "BAR b: a 64-bit prefetchable memory BAR (raw 0xFEA0000C / 0, after all ones 0xFFF0000C / 0xFFFFFFFF)" {
    const b = pci.decodeBar(0xFEA0_000C, 0xFFF0_000C, 0, 0xFFFF_FFFF);
    try std.testing.expect(b.is64 and b.prefetchable);
    try std.testing.expectEqual(@as(u64, 0x10_0000), b.size);
    try std.testing.expectEqual(@as(u64, 0xFEA0_0000), b.base);
}
test "BAR c: a 32-bit memory BAR of 16 KiB (raw 0xFEB00000, after all ones 0xFFFFC000)" {
    const b = pci.decodeBar(0xFEB0_0000, 0xFFFF_C000, 0, 0);
    try std.testing.expect(!b.is64 and !b.prefetchable);
    try std.testing.expectEqual(@as(u64, 0x4000), b.size);
}
