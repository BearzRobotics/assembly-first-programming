//! Exercise 5: a function that says whether an MBR is the "protective" MBR of a GPT disk, and its tests. Run it with
//!   zig test --dep parts -Mroot=ex5_test.zig -Mparts=../../../chapters/16-understanding-the-boot-process/src/parts.zig
const std = @import("std");
const parts = @import("parts");

/// A protective MBR has exactly one partition, of type 0xEE, and no other entries.
pub fn isProtective(m: parts.Mbr) bool {
    var n: usize = 0;
    var ee = false;
    for (m.parts) |maybe| {
        const p = maybe orelse continue;
        n += 1;
        if (p.kind == 0xEE) ee = true;
    }
    return m.signature_ok and n == 1 and ee;
}

fn sector(kinds: []const u8) [parts.sector]u8 {
    var s: [parts.sector]u8 = @splat(0);
    s[510] = 0x55;
    s[511] = 0xAA;
    for (kinds, 0..) |k, i| {
        s[446 + 16 * i + 4] = k;
        std.mem.writeInt(u32, s[446 + 16 * i + 8 ..][0..4], 1, .little);
        std.mem.writeInt(u32, s[446 + 16 * i + 12 ..][0..4], 100, .little);
    }
    return s;
}

test "a lone 0xEE entry is protective" {
    const s = sector(&.{0xEE});
    try std.testing.expect(isProtective(parts.parseMbr(&s)));
}

test "an ordinary MBR is not" {
    const s = sector(&.{ 0x83, 0xEF });
    try std.testing.expect(!isProtective(parts.parseMbr(&s)));
}

test "0xEE next to another entry is not (that would be a hybrid MBR)" {
    const s = sector(&.{ 0xEE, 0x83 });
    try std.testing.expect(!isProtective(parts.parseMbr(&s)));
}

test "without the 55 AA signature nothing is protective" {
    var s = sector(&.{0xEE});
    s[511] = 0;
    try std.testing.expect(!isProtective(parts.parseMbr(&s)));
}
