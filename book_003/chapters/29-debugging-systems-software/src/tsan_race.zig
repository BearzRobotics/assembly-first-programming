//! tsan_race: two threads add to one counter without synchronization. Built with ThreadSanitizer in section 29.9.
const std = @import("std");

var counter: u64 = 0;
const rounds = 200_000;

fn worker() void {
    var i: usize = 0;
    while (i < rounds) : (i += 1) {
        const p: *volatile u64 = &counter;
        p.* += 1;
    }
}

pub fn main() !void {
    const a = try std.Thread.spawn(.{}, worker, .{});
    const b = try std.Thread.spawn(.{}, worker, .{});
    a.join();
    b.join();
    std.debug.print("counter = {d} (expected {d})\n", .{ counter, 2 * rounds });
}
