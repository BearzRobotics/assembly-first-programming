//! workq: a master and N forked workers computing an FNV-1a 64-bit hash for each chunk of one shared input.
//!   workq [--workers N] [--chunks C] [--crash K]
//! The input (1 MiB of a fixed pattern) lives in a memfd that every process maps: nothing is copied. Jobs and results
//! travel over one SOCK_SEQPACKET socketpair per worker (message boundaries, reliable, in order). The master waits for
//! all workers with epoll. `--crash K` makes worker K die after it has been given its first job; the master sees the
//! hang-up, queues that job again and the final output is the same.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

pub const input_len = 1 << 20;
const quit_job: u32 = 0xffff_ffff;
const max_workers = 16;

/// The byte at position i of the input. (A Python model of the same formula is in fuzz_workq.py.)
pub fn inputByte(i: usize) u8 {
    return @truncate(i *% 131 +% (i >> 3));
}

pub fn fnv1a(data: []const u8) u64 {
    var h: u64 = 0xcbf29ce484222325;
    for (data) |b| h = (h ^ b) *% 0x100000001b3;
    return h;
}

const Result = extern struct { chunk: u32, pad: u32 = 0, hash: u64 };

fn chunkRange(chunk: u32, chunks: u32) struct { start: usize, len: usize } {
    const base = input_len / chunks;
    const start = @as(usize, chunk) * base;
    const len = if (chunk == chunks - 1) input_len - start else base; // the last chunk takes the remainder
    return .{ .start = start, .len = len };
}

fn worker(sock: i32, input: []const u8, chunks: u32, crash: bool) noreturn {
    while (true) {
        var job: u32 = 0;
        const n = linux.read(sock, @ptrCast(&job), 4);
        if (linux.errno(n) != .SUCCESS or n != 4 or job == quit_job) sys.exit(0);
        if (crash) sys.exit(9); // dies with a job in hand, without an answer
        const r = chunkRange(job, chunks);
        const res: Result = .{ .chunk = job, .hash = fnv1a(input[r.start..][0..r.len]) };
        _ = linux.write(sock, @ptrCast(&res), @sizeOf(Result));
    }
}

const Slot = struct { fd: i32 = -1, pid: i32 = 0, job: ?u32 = null, alive: bool = false };

pub fn main(init: std.process.Init) !void {
    var n_workers: u32 = 4;
    var chunks: u32 = 16;
    var crash: ?u32 = null;
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| {
        const v = it.next() orelse sys.exit(2);
        const num = std.fmt.parseInt(u32, v, 10) catch sys.exit(2);
        if (std.mem.eql(u8, a, "--workers")) n_workers = num else if (std.mem.eql(u8, a, "--chunks")) chunks = num else if (std.mem.eql(u8, a, "--crash")) crash = num else sys.exit(2);
    }
    if (n_workers == 0 or n_workers > max_workers or chunks == 0 or chunks > 1024) sys.exit(2);

    // the shared input: one memfd, mapped by everybody (the mapping is inherited across fork)
    const mfd: i32 = @intCast(try sys.check(linux.memfd_create("workq-input", linux.MFD.CLOEXEC)));
    _ = try sys.check(linux.ftruncate(mfd, input_len));
    const addr = try sys.check(linux.mmap(null, input_len, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, mfd, 0));
    const input: []u8 = @as([*]u8, @ptrFromInt(addr))[0..input_len];
    for (input, 0..) |*b, i| b.* = inputByte(i);

    const ep: i32 = @intCast(try sys.check(linux.epoll_create1(linux.EPOLL.CLOEXEC)));
    var slots: [max_workers]Slot = @splat(.{});
    for (0..n_workers) |w| {
        var sp: [2]i32 = undefined;
        _ = try sys.check(linux.socketpair(linux.AF.UNIX, linux.SOCK.SEQPACKET | linux.SOCK.CLOEXEC, 0, &sp));
        const pid = try sys.fork();
        if (pid == 0) {
            for (slots[0..w]) |s| if (s.fd >= 0) sys.close(s.fd); // earlier workers' sockets are not ours
            sys.close(sp[0]);
            worker(sp[1], input, chunks, crash != null and crash.? == w);
        }
        sys.close(sp[1]);
        slots[w] = .{ .fd = sp[0], .pid = pid, .alive = true };
        var ev: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = w } };
        _ = try sys.check(linux.epoll_ctl(ep, linux.EPOLL.CTL_ADD, sp[0], &ev));
    }

    var hashes: [1024]u64 = undefined;
    var done: [1024]bool = @splat(false);
    var pending: [2048]u32 = undefined; // a stack of chunk numbers still to hand out (next to run on top)
    var n_pending: usize = 0;
    var c = chunks;
    while (c > 0) {
        c -= 1;
        pending[n_pending] = c;
        n_pending += 1;
    }
    var finished: u32 = 0;
    var rerun: u32 = 0;
    var crashed: u32 = 0;
    var alive = n_workers;

    while (finished < chunks) {
        // hand a job to every idle worker
        for (slots[0..n_workers]) |*s| {
            if (!s.alive or s.job != null or n_pending == 0) continue;
            n_pending -= 1;
            const job = pending[n_pending];
            _ = try sys.check(linux.write(s.fd, @ptrCast(&job), 4));
            s.job = job;
        }
        var events: [max_workers]linux.epoll_event = undefined;
        const n = sys.check(linux.epoll_wait(ep, &events, events.len, 5000)) catch continue;
        if (n == 0) {
            sys.eprint("workq: no worker answered within 5 s\n", .{});
            sys.exit(1);
        }
        for (events[0..n]) |e| {
            const s = &slots[e.data.u64];
            var res: Result = undefined;
            const got = linux.read(s.fd, @ptrCast(&res), @sizeOf(Result));
            if (linux.errno(got) == .SUCCESS and got == @sizeOf(Result)) {
                hashes[res.chunk] = res.hash;
                if (!done[res.chunk]) finished += 1;
                done[res.chunk] = true;
                s.job = null;
            } else { // end of file (or an error): the worker is gone
                _ = linux.epoll_ctl(ep, linux.EPOLL.CTL_DEL, s.fd, null);
                sys.close(s.fd);
                s.alive = false;
                alive -= 1;
                crashed += 1;
                if (s.job) |j| { // give its job to somebody else
                    pending[n_pending] = j;
                    n_pending += 1;
                    rerun += 1;
                    s.job = null;
                }
                if (alive == 0 and finished < chunks) {
                    sys.eprint("workq: every worker died\n", .{});
                    sys.exit(1);
                }
            }
        }
    }

    // tell the live workers to stop, and collect every child
    for (slots[0..n_workers]) |*s| if (s.alive) {
        const q = quit_job;
        _ = linux.write(s.fd, @ptrCast(&q), 4);
    };
    var clean: u32 = 0;
    for (slots[0..n_workers]) |s| {
        const st = try sys.waitFor(s.pid);
        if (sys.exitCode(st)) |code| if (code == 0) {
            clean += 1;
        };
    }
    var all: u64 = 0;
    for (hashes[0..chunks], 0..) |h, i| {
        sys.print("chunk {d:0>2} {x:0>16}\n", .{ i, h });
        all ^= h;
    }
    sys.print("combined xor {x:0>16}\n", .{all});
    sys.print("workers crashed: {d}, jobs re-run: {d}, workers that exited cleanly: {d}\n", .{ crashed, rerun, clean });
}

test "the hash and the chunking" {
    try std.testing.expectEqual(@as(u64, 0xcbf29ce484222325), fnv1a(""));
    try std.testing.expectEqual(@as(u64, 0xaf63dc4c8601ec8c), fnv1a("a")); // the published FNV-1a 64 test vector for "a"
    var total: usize = 0;
    for (0..7) |c| total += chunkRange(@intCast(c), 7).len;
    try std.testing.expectEqual(@as(usize, input_len), total);
}
