//! The pure part of PCI: configuration addresses, class names, BAR decoding. No hardware access: unit-tested on the host.
const std = @import("std");

/// Configuration mechanism #1: write this to I/O port 0xCF8, then read or write the data at port 0xCFC.
pub fn configAddress(bus: u8, dev: u5, func: u3, offset: u8) u32 {
    return 0x8000_0000 | @as(u32, bus) << 16 | @as(u32, dev) << 11 | @as(u32, func) << 8 | (offset & 0xFC);
}

pub fn className(class: u8, subclass: u8) []const u8 {
    return switch (@as(u16, class) << 8 | subclass) {
        0x0000 => "unclassified",
        0x0100 => "SCSI controller",
        0x0101 => "IDE controller",
        0x0106 => "SATA controller",
        0x0108 => "NVMe controller",
        0x0200 => "Ethernet controller",
        0x0300 => "VGA controller",
        0x0600 => "host bridge",
        0x0601 => "ISA bridge",
        0x0604 => "PCI bridge",
        0x0680 => "other bridge",
        0x0700 => "serial controller",
        0x0780 => "communication controller",
        0x0880 => "system peripheral",
        0x00FF => "unassigned class",
        else => if (class == 0x0F) "other" else "class not in this table",
    };
}

pub const BarKind = enum { memory, io };

pub const Bar = struct {
    kind: BarKind,
    is64: bool,
    prefetchable: bool,
    /// Size in bytes; 0 means the BAR is not implemented (it reads back zero after the all-ones write).
    size: u64,
    /// The address the firmware assigned (what the BAR held before the probe).
    base: u64,
};

/// Decode a BAR from the value it held (`raw`), the value it read back after all ones were written (`probe`), and, for a 64-bit
/// BAR, the same two words of the next BAR (`raw_hi`, `probe_hi`; pass 0 for a 32-bit BAR).
pub fn decodeBar(raw: u32, probe: u32, raw_hi: u32, probe_hi: u32) Bar {
    if (probe == 0 and probe_hi == 0) return .{ .kind = .memory, .is64 = false, .prefetchable = false, .size = 0, .base = 0 };
    if (raw & 1 == 1) { // I/O space: bit 0 is 1, bit 1 is reserved, the address is in bits 31:2
        const mask: u32 = 0xFFFF_FFFC;
        return .{ .kind = .io, .is64 = false, .prefetchable = false, .size = (~(probe & mask) +% 1) & 0xFFFF, .base = raw & mask };
    }
    const is64 = (raw >> 1) & 3 == 2; // bits 2:1 = type: 00 32-bit, 10 64-bit
    const pf = raw & 8 != 0;
    if (!is64) {
        return .{ .kind = .memory, .is64 = false, .prefetchable = pf, .size = (~(probe & 0xFFFF_FFF0) +% 1) & 0xFFFF_FFFF, .base = raw & 0xFFFF_FFF0 };
    }
    const full_probe = @as(u64, probe_hi) << 32 | (probe & 0xFFFF_FFF0);
    return .{ .kind = .memory, .is64 = true, .prefetchable = pf, .size = ~full_probe +% 1, .base = @as(u64, raw_hi) << 32 | (raw & 0xFFFF_FFF0) };
}

test "configuration address" {
    try std.testing.expectEqual(@as(u32, 0x8000_0000), configAddress(0, 0, 0, 0));
    try std.testing.expectEqual(@as(u32, 0x8000_FB10), configAddress(0, 0x1F, 3, 0x10));
    try std.testing.expectEqual(@as(u32, 0x8001_0800), configAddress(1, 1, 0, 0));
    try std.testing.expectEqual(@as(u32, 0x8000_0008), configAddress(0, 0, 0, 0x0B)); // the offset is rounded down to a dword
}

test "class names" {
    try std.testing.expectEqualStrings("ISA bridge", className(0x06, 0x01));
    try std.testing.expectEqualStrings("host bridge", className(0x06, 0x00));
}

test "decode a 1 MiB memory BAR" {
    const b = decodeBar(0xFEB0_0000, 0xFFF0_0000, 0, 0);
    try std.testing.expectEqual(BarKind.memory, b.kind);
    try std.testing.expect(!b.is64);
    try std.testing.expectEqual(@as(u64, 0x10_0000), b.size);
    try std.testing.expectEqual(@as(u64, 0xFEB0_0000), b.base);
}

test "decode an I/O BAR" {
    const b = decodeBar(0xC041, 0xFFFF_FF01, 0, 0);
    try std.testing.expectEqual(BarKind.io, b.kind);
    try std.testing.expectEqual(@as(u64, 0x100), b.size);
    try std.testing.expectEqual(@as(u64, 0xC040), b.base);
}

test "decode a 64-bit prefetchable BAR of 4 GiB" {
    const b = decodeBar(0x0000_000C, 0x0000_0000, 0x0000_0010, 0xFFFF_FFFF);
    try std.testing.expect(b.is64 and b.prefetchable);
    try std.testing.expectEqual(@as(u64, 0x1_0000_0000), b.size);
    try std.testing.expectEqual(@as(u64, 0x10_0000_0000), b.base);
}

test "a BAR that reads back zero is not implemented" {
    try std.testing.expectEqual(@as(u64, 0), decodeBar(0, 0, 0, 0).size);
}
