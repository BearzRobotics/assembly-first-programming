const std = @import("std");

// B.2: a tagged union and a switch over it
const Shape = union(enum) {
    circle: f64,
    rect: struct { w: f64, h: f64 },

    fn area(s: Shape) f64 {
        return switch (s) {
            .circle => |r| 3.0 * r * r,
            .rect => |r| r.w * r.h,
        };
    }
};

// B.3: errors are values
const ParseError = error{ Empty, NotANumber };

fn parse(s: []const u8) ParseError!u32 {
    if (s.len == 0) return error.Empty;
    return std.fmt.parseInt(u32, s, 10) catch error.NotANumber;
}

// B.4: layouts
const Plain = struct { a: u8, b: u32, c: u8 };
const Ext = extern struct { a: u8, b: u32, c: u8 };
const Flags = packed struct(u8) { read: bool, write: bool, exec: bool, _pad: u5 = 0 };

// B.5: comptime
fn fib(comptime n: u32) u32 {
    return if (n < 2) n else fib(n - 1) + fib(n - 2);
}

test "tagged union" {
    try std.testing.expectEqual(@as(f64, 12.0), (Shape{ .rect = .{ .w = 3, .h = 4 } }).area());
}

test "errors" {
    try std.testing.expectEqual(@as(u32, 42), try parse("42"));
    try std.testing.expectError(error.Empty, parse(""));
    try std.testing.expectError(error.NotANumber, parse("4x"));
}

test "layouts" {
    try std.testing.expectEqual(@as(usize, 8), @sizeOf(Plain));
    try std.testing.expectEqual(@as(usize, 12), @sizeOf(Ext));
    try std.testing.expectEqual(@as(usize, 4), @offsetOf(Ext, "b"));
    try std.testing.expectEqual(@as(usize, 1), @sizeOf(Flags));
    try std.testing.expectEqual(@as(u8, 0b101), @as(u8, @bitCast(Flags{ .read = true, .write = false, .exec = true })));
}

test "comptime" {
    const f10 = comptime fib(10);
    try std.testing.expectEqual(@as(u32, 55), f10);
}

test "allocators" {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    defer std.testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var list: std.ArrayList(u32) = .empty;
    defer list.deinit(gpa.allocator());
    try list.append(gpa.allocator(), 7);
    try std.testing.expectEqual(@as(usize, 1), list.items.len);

    var buf: [64]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    _ = try fba.allocator().alloc(u8, 64);
    try std.testing.expectError(error.OutOfMemory, fba.allocator().alloc(u8, 1));
}

test "slices and sentinels" {
    const s: [:0]const u8 = "hi";
    try std.testing.expectEqual(@as(usize, 2), s.len);
    try std.testing.expectEqual(@as(u8, 0), s[s.len]);
}
