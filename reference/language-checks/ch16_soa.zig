// Chapter 16: Zig's std.MultiArrayList stores a list of structs as a structure of arrays: one array per field.
const std = @import("std");
const Character = struct { xp: u32, hp_max: u16, hp_cur: u16, name_len: u8, name: [32]u8, class_id: u8, level: u8, scores: [6]u8 };
const N = 1_000_000;
const R = 50;
fn nowMs() f64 {
    var ts: std.os.linux.timespec = undefined;
    _ = std.os.linux.clock_gettime(.MONOTONIC, &ts);
    return @as(f64, @floatFromInt(ts.sec)) * 1000.0 + @as(f64, @floatFromInt(ts.nsec)) / 1e6;
}
pub fn main() !void {
    const alloc = std.heap.page_allocator;
    var list: std.MultiArrayList(Character) = .{};
    defer list.deinit(alloc);
    try list.setCapacity(alloc, N);
    var plain = try alloc.alloc(Character, N);
    defer alloc.free(plain);
    var i: u32 = 0;
    while (i < N) : (i += 1) {
        const c: Character = .{ .xp = i & 1023, .hp_max = 0, .hp_cur = 0, .name_len = 0, .name = undefined, .class_id = 0, .level = 0, .scores = undefined };
        list.appendAssumeCapacity(c);
        plain[i] = c;
    }
    const field_bytes = comptime blk: {
        var total: usize = 0;
        for (std.meta.fieldNames(Character)) |n| total += @sizeOf(@FieldType(Character, n));
        break :blk total;
    };
    std.debug.print("Zig: @sizeOf(Character) = {}, but its fields add up to {}: a MultiArrayList stores each field in its own array, so there is no padding\n", .{ @sizeOf(Character), field_bytes });
    var sum: u32 = 0;
    var t0 = nowMs();
    var p: u32 = 0;
    while (p < R) : (p += 1) {
        sum = 0;
        std.mem.doNotOptimizeAway(plain.ptr);
        for (plain) |c| sum +%= c.xp;
    }
    var t1 = nowMs();
    std.debug.print("Zig: []Character, total xp {}: {d:.0} ms\n", .{ sum, t1 - t0 });
    t0 = nowMs();
    p = 0;
    while (p < R) : (p += 1) {
        sum = 0;
        const xs = list.items(.xp);
        std.mem.doNotOptimizeAway(xs.ptr);
        for (xs) |x| sum +%= x;
    }
    t1 = nowMs();
    std.debug.print("Zig: MultiArrayList, list.items(.xp), total xp {}: {d:.0} ms\n", .{ sum, t1 - t0 });

    // removal the way Chapter 16 does it: the last element moves into the hole (no sliding, order is not kept)
    var small: std.MultiArrayList(Character) = .{};
    defer small.deinit(alloc);
    const blank: Character = .{ .xp = 0, .hp_max = 0, .hp_cur = 0, .name_len = 0, .name = undefined, .class_id = 0, .level = 1, .scores = undefined };
    for ([_]u32{ 100, 250, 7 }) |x| {
        var c = blank;
        c.xp = x;
        try small.append(alloc, c);
    }
    small.swapRemove(0);
    std.debug.print("Zig: MultiArrayList of xp 100, 250, 7 after swapRemove(0): xp column = {any}, small.get(0).xp = {}\n", .{ small.items(.xp), small.get(0).xp });
}
