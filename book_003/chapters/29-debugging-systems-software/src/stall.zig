//! stall: programs that do not crash and do not finish. `stall NAME` runs one; the chapter attaches to it from outside.
//!   deadlock  two threads take two locks in opposite orders (a barrier makes it happen every time)
//!   spin      one thread loops forever doing arithmetic
//!   block     reads standard input, which nobody writes
//!   race      two threads add to a shared counter without a lock and print the total
const std = @import("std");
const linux = std.os.linux;

/// A mutex from one word and the futex system call (Chapter 5, section 5.7, explains it): 0 free, 1 locked, 2 locked with sleepers.
const Mutex = struct {
    word: std.atomic.Value(u32) = .init(0),

    fn lock(m: *Mutex) void {
        if (m.word.cmpxchgStrong(0, 1, .acquire, .monotonic) == null) return;
        while (m.word.swap(2, .acquire) != 0) _ = linux.futex_4arg(&m.word.raw, .{ .cmd = .WAIT, .private = true }, 2, null);
    }

    fn unlock(m: *Mutex) void {
        if (m.word.swap(0, .release) == 2) _ = linux.futex_3arg(&m.word.raw, .{ .cmd = .WAKE, .private = true }, 1);
    }
};

/// With ATTACH=1 in the environment, let any process of this user attach a debugger to us: this machine's Yama setting
/// (kernel.yama.ptrace_scope = 1) otherwise allows only a parent to do that. See section 29.7.
fn allowAttach(init: std.process.Init) void {
    if (init.environ_map.get("ATTACH") != null)
        _ = linux.prctl(@intFromEnum(linux.PR.SET_PTRACER), linux.PR.SET_PTRACER_ANY, 0, 0, 0);
}

var lock_a: Mutex = .{};
var lock_b: Mutex = .{};
var holding: std.atomic.Value(u32) = .init(0);

fn rendezvous() void {
    _ = holding.fetchAdd(1, .acq_rel);
    while (holding.load(.acquire) < 2) std.atomic.spinLoopHint(); // both threads hold their first lock before either asks for the second
}

noinline fn first_then_second(first: *Mutex, second: *Mutex) void {
    first.lock();
    rendezvous();
    second.lock(); // the other thread holds it and is waiting for ours: nobody will ever get here
    second.unlock();
    first.unlock();
}

fn worker_ab() void {
    first_then_second(&lock_a, &lock_b);
}

fn worker_ba() void {
    first_then_second(&lock_b, &lock_a);
}

var shared: u64 = 0;

fn adder() void {
    var i: usize = 0;
    while (i < 1_000_000) : (i += 1) {
        const p: *volatile u64 = &shared;
        p.* += 1;
    }
}

noinline fn spin_forever() noreturn {
    var x: u64 = 1;
    while (true) x = x *% 6364136223846793005 +% 1442695040888963407;
}

pub fn main(init: std.process.Init) !void {
    allowAttach(init);
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const name = it.next() orelse "usage";
    if (std.mem.eql(u8, name, "deadlock")) {
        const a = try std.Thread.spawn(.{}, worker_ab, .{});
        const b = try std.Thread.spawn(.{}, worker_ba, .{});
        std.debug.print("deadlock: two threads started\n", .{});
        a.join();
        b.join();
    } else if (std.mem.eql(u8, name, "spin")) {
        std.debug.print("spin: looping\n", .{});
        spin_forever();
    } else if (std.mem.eql(u8, name, "block")) {
        std.debug.print("block: waiting for input\n", .{});
        var buf: [16]u8 = undefined;
        const n = linux.read(0, &buf, buf.len);
        std.debug.print("block: read {d}\n", .{n});
    } else if (std.mem.eql(u8, name, "race")) {
        const a = try std.Thread.spawn(.{}, adder, .{});
        const b = try std.Thread.spawn(.{}, adder, .{});
        a.join();
        b.join();
        std.debug.print("race: {s}\n", .{if (shared == 2_000_000) "no update was lost (this time)" else "updates were lost"});
    } else {
        std.debug.print("usage: stall deadlock|spin|block|race\n", .{});
        std.process.exit(2);
    }
}
