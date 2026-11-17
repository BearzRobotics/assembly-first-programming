// Chapter 20 in Zig: std.sort (pdq = unstable, block = stable, insertion), lowerBound / upperBound, and DynamicBitSet.
// Each sort takes a context and a lessThan function: Zig's version of the comparison callback.
const std = @import("std");

const N = 2000;
const Counter = struct {
    n: usize = 0,
    fn lessThan(self: *Counter, a: u32, b: u32) bool {
        self.n += 1;
        return a < b;
    }
};
const Item = struct { key: u32, index: u32 };
fn itemLess(_: void, a: Item, b: Item) bool {
    return a.key < b.key;
}

fn data(kind: []const u8, buf: []u32) void {
    var r: u32 = 12345;
    for (buf, 0..) |*v, i| {
        r = r *% 1664525 +% 1013904223;
        v.* = switch (kind[0]) {
            'r' => if (kind[1] == 'a') r >> 8 else @intCast(N - i),
            's' => @intCast(i),
            else => 7,
        };
    }
}

fn count(kind: []const u8, which: u8) usize {
    var buf: [N]u32 = undefined;
    data(kind, &buf);
    var c = Counter{};
    switch (which) {
        0 => std.sort.pdq(u32, &buf, &c, Counter.lessThan),
        1 => std.sort.block(u32, &buf, &c, Counter.lessThan),
        else => std.sort.insertion(u32, &buf, &c, Counter.lessThan),
    }
    return c.n;
}

fn stableOnTies(which: u8) bool {
    var items: [30]Item = undefined;
    for (&items, 0..) |*it, i| it.* = .{ .key = @intCast(i % 3), .index = @intCast(i) };
    switch (which) {
        0 => std.sort.pdq(Item, &items, {}, itemLess),
        1 => std.sort.block(Item, &items, {}, itemLess),
        else => std.sort.insertion(Item, &items, {}, itemLess),
    }
    for (items[1..], 1..) |it, i| if (it.key == items[i - 1].key and it.index < items[i - 1].index) return false;
    return true;
}

pub fn main() !void {
    const names = [_][]const u8{ "sort.pdq", "sort.block", "sort.insertion" };
    for (names, 0..) |name, w| {
        const which: u8 = @intCast(w);
        std.debug.print("Zig     {s:<22}random {}  sorted {}  reversed {}  equal {}  stable: {s}\n", .{
            name, count("random", which), count("sorted", which), count("reversed", which), count("equal", which),
            if (stableOnTies(which)) "yes" else "no",
        });
    }
    var s: [N]u32 = undefined;
    data("random", &s);
    std.sort.pdq(u32, &s, {}, std.sort.asc(u32));
    const key: u32 = 5_000_000;
    const lower = std.sort.lowerBound(u32, &s, key, struct {
        fn order(k: u32, v: u32) std.math.Order { return std.math.order(k, v); }
    }.order);
    const upper = std.sort.upperBound(u32, &s, key, struct {
        fn order(k: u32, v: u32) std.math.Order { return std.math.order(k, v); }
    }.order);
    std.debug.print("Zig     lowerBound({}) = {}, upperBound = {}\n", .{ key, lower, upper });
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa.deinit();
    var marks = try std.bit_set.DynamicBitSet.initEmpty(gpa.allocator(), 70);
    defer marks.deinit();
    for ([_]usize{ 2, 5, 64, 69 }) |b| marks.set(b);
    var it = marks.iterator(.{});
    var first: usize = 0;
    while (it.next()) |b| { if (b >= 6) { first = b; break; } }
    std.debug.print("Zig     marks {{2,5,64,69}}: count {}, first set bit at or after 6: {}\n", .{ marks.count(), first });
}
