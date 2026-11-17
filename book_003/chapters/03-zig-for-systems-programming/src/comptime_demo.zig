// 3.4: comptime runs ordinary Zig code while compiling. Tables, generic types and layout checks cost nothing at run time.
const std = @import("std");
const pr = @import("pr.zig");

// A CRC-32 lookup table, computed by the compiler.
const crc_table = blk: {
    @setEvalBranchQuota(5000); // the compiler stops runaway compile-time loops at 1000 backward branches unless told otherwise
    var t: [256]u32 = undefined;
    for (0..256) |i| {
        var c: u32 = @intCast(i);
        for (0..8) |_| c = if (c & 1 != 0) 0xEDB88320 ^ (c >> 1) else c >> 1;
        t[i] = c;
    }
    break :blk t;
};

fn crc32(data: []const u8) u32 {
    var c: u32 = 0xFFFFFFFF;
    for (data) |b| c = crc_table[(c ^ b) & 0xFF] ^ (c >> 8);
    return ~c;
}

// A function that returns a TYPE: a generic fixed-capacity stack.
fn Stack(comptime T: type, comptime N: usize) type {
    return struct {
        items: [N]T = undefined,
        len: usize = 0,
        const Self = @This();
        fn push(self: *Self, v: T) error{Full}!void {
            if (self.len == N) return error.Full;
            self.items[self.len] = v;
            self.len += 1;
        }
        fn pop(self: *Self) ?T {
            if (self.len == 0) return null;
            self.len -= 1;
            return self.items[self.len];
        }
    };
}

// A layout that a file format depends on, checked at compile time: change a field and the build stops.
const Header = extern struct { magic: u32, version: u16, flags: u16, length: u64 };
comptime {
    std.debug.assert(@sizeOf(Header) == 16);
    std.debug.assert(@offsetOf(Header, "length") == 8);
}

fn describe(comptime T: type) void {
    pr.print("{s}:\n", .{@typeName(T)});
    // In Zig 0.17.1 std.meta.fields is gone ("deprecated in favor of @typeInfo"): @typeInfo carries parallel arrays.
    const info = @typeInfo(T).@"struct";
    inline for (info.field_names, info.field_types) |name, ty| {
        pr.print("  {s:<8} {s:<4} offset {d}\n", .{ name, @typeName(ty), @offsetOf(T, name) });
    }
}

pub fn main() !void {
    pr.print("crc32(\"123456789\") = 0x{X}, std.hash.Crc32 says 0x{X}\n", .{ crc32("123456789"), std.hash.Crc32.hash("123456789") });
    pr.print("the table is {d} bytes of read-only data\n", .{@sizeOf(@TypeOf(crc_table))});
    var s: Stack(u8, 2) = .{};
    try s.push(1);
    try s.push(2);
    if (s.push(3)) |_| {} else |e| pr.print("push on a full Stack(u8, 2): error.{s}\n", .{@errorName(e)});
    pr.print("pop: {?d}, then {?d}, then {?d}\n", .{ s.pop(), s.pop(), s.pop() });
    pr.print("Stack(u8, 2) is {d} bytes, Stack(u64, 8) is {d} bytes\n", .{ @sizeOf(Stack(u8, 2)), @sizeOf(Stack(u64, 8)) });
    describe(Header);
}
