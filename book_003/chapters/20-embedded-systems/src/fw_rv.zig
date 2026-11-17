//! The RISC-V firmware of this chapter: what a microcontroller program does first, on a machine we can run.
const std = @import("std");
const rv = @import("rv.zig");
comptime {
    _ = @import("start_rv.zig");
}

var counter: u32 = 41; // .data: initialised, so the image must carry the 41
var table: [16]u32 = std.mem.zeroes([16]u32); // .bss: all zero, so the image carries only its size
var pool_memory: [256]u8 align(8) = undefined;

pub fn main() void {
    rv.puts("fw-rv: up\n");
    rv.print("hart id: {d}\n", .{rv.csrr("mhartid")});

    // misa: bits 25:0 say which extensions this core implements (bit 0 = A, bit 1 = B, ... bit 25 = Z); the top bits say the width.
    const misa = rv.csrr("misa");
    var letters: [26]u8 = undefined;
    var n: usize = 0;
    for (0..26) |i| {
        if (misa >> @intCast(i) & 1 != 0) {
            letters[n] = @intCast('A' + i);
            n += 1;
        }
    }
    rv.print("misa extensions: {s}\n", .{letters[0..n]});

    counter += 1;
    var zeroes: u32 = 0;
    const seen: *volatile [16]u32 = &table; // volatile: otherwise the compiler, knowing the table is never written, folds the loop away
    for (seen) |t| zeroes += @intFromBool(t == 0);
    rv.print("data: counter is {d}; bss: {d} of 16 words are zero\n", .{ counter, zeroes });

    const wanted: u64 = rv.TIMEBASE_HZ / 1000; // 1 ms
    const t0 = rv.mtime();
    rv.delayTicks(wanted);
    const waited = rv.mtime() - t0;
    rv.print("delay of {d} ticks (1 ms) waited at least that long: {s}\n", .{ wanted, if (waited >= wanted) "yes" else "no" });

    // No heap: a fixed 256-byte pool, allocated from and freed in one go.
    var fba = std.heap.FixedBufferAllocator.init(&pool_memory);
    const a = fba.allocator();
    const x = a.alloc(u32, 10) catch unreachable;
    const y = a.alloc(u8, 100) catch unreachable;
    _ = .{ x, y };
    rv.print("pool: {d} of 256 bytes used; a 200-byte request fails: {s}\n", .{ fba.end_index, if (a.alloc(u8, 200)) |_| "no" else |_| "yes" });
    rv.puts("fw-rv: done\n");
    rv.exit(0);
}
