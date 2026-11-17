//! The test every allocator in this chapter must pass: random allocations, frees and in-place resizes with random sizes and
//! alignments, a pattern written into every live block, and four checks: the pointer is aligned, no two live blocks overlap,
//! the pattern is intact when the block dies, and an optional invariant hook (the free list's own check) holds after each step.
const std = @import("std");
const Allocator = std.mem.Allocator;

pub const Config = struct {
    seed: u64 = 1,
    steps: usize = 20000,
    max_len: usize = 600,
    live_max: usize = 64,
    hook_ctx: ?*anyopaque = null,
    hook: ?*const fn (*anyopaque) anyerror!void = null,
};

pub const Result = struct { allocs: usize = 0, failed_allocs: usize = 0, frees: usize = 0, resizes: usize = 0, resizes_in_place: usize = 0 };

const Live = struct { mem: []u8, align_bytes: usize, tag: u8 };

fn fill(l: Live, from: usize) void {
    @memset(l.mem[from..], l.tag);
}

fn verify(l: Live, upto: usize) !void {
    for (l.mem[0..upto]) |b| if (b != l.tag) return error.Corrupted;
}

pub fn run(a: Allocator, cfg: Config) !Result {
    var prng = std.Random.DefaultPrng.init(cfg.seed);
    const rnd = prng.random();
    var live: [256]Live = undefined;
    var n: usize = 0;
    var r: Result = .{};
    var next_tag: u8 = 1;
    const aligns = [_]usize{ 1, 2, 4, 8, 16, 16, 16, 32, 64 };
    for (0..cfg.steps) |_| {
        const op = rnd.uintLessThan(u8, 10);
        if ((op < 5 and n < cfg.live_max) or n == 0) {
            const len = 1 + rnd.uintLessThan(usize, if (rnd.boolean()) 64 else cfg.max_len);
            const ab = aligns[rnd.uintLessThan(usize, aligns.len)];
            const al: std.mem.Alignment = .fromByteUnits(ab);
            r.allocs += 1;
            const p = a.rawAlloc(len, al, 0) orelse {
                r.failed_allocs += 1;
                continue;
            };
            if (@intFromPtr(p) % ab != 0) return error.Misaligned;
            const l: Live = .{ .mem = p[0..len], .align_bytes = ab, .tag = next_tag };
            next_tag = if (next_tag == 255) 1 else next_tag + 1;
            for (live[0..n]) |o| {
                const a0 = @intFromPtr(l.mem.ptr);
                const o0 = @intFromPtr(o.mem.ptr);
                if (a0 < o0 + o.mem.len and o0 < a0 + l.mem.len) return error.Overlap;
            }
            fill(l, 0);
            live[n] = l;
            n += 1;
        } else if (op < 8) {
            const i = rnd.uintLessThan(usize, n);
            const l = live[i];
            try verify(l, l.mem.len);
            a.rawFree(l.mem, .fromByteUnits(l.align_bytes), 0);
            r.frees += 1;
            n -= 1;
            live[i] = live[n];
        } else {
            const i = rnd.uintLessThan(usize, n);
            var l = live[i];
            const new_len = 1 + rnd.uintLessThan(usize, cfg.max_len);
            r.resizes += 1;
            if (a.rawResize(l.mem, .fromByteUnits(l.align_bytes), new_len, 0)) {
                r.resizes_in_place += 1;
                const old = l.mem.len;
                try verify(l, @min(old, new_len)); // a shrink gives the tail back: only the bytes we keep must be intact
                l.mem = l.mem.ptr[0..new_len];
                if (new_len > old) fill(l, old);
                live[i] = l;
            }
        }
        if (cfg.hook) |h| try h(cfg.hook_ctx.?);
    }
    for (live[0..n]) |l| {
        try verify(l, l.mem.len);
        a.rawFree(l.mem, .fromByteUnits(l.align_bytes), 0);
    }
    return r;
}
