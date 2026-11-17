//! hang (fixed): the worker takes exactly the three jobs the producer sends. The original waited for four. A worker thread takes jobs from a producer (the main thread). The program never finishes. Diagnose it from outside (the
//! challenge of Chapter 29): read this source only after you have a diagnosis.
const std = @import("std");
const linux = std.os.linux;

var ready: std.atomic.Value(u32) = .init(0); // 0: no job, 1: job waiting
var job: u32 = 0;
var done: std.atomic.Value(u32) = .init(0);

fn worker() void {
    var sum: u32 = 0;
    var seen: u32 = 0;
    while (seen < 3) {
        // wait until a job is announced
        while (ready.load(.acquire) == 0) _ = linux.futex_4arg(&ready.raw, .{ .cmd = .WAIT, .private = true }, 0, null);
        sum += job;
        ready.store(0, .release);
        seen += 1;
    }
    std.debug.print("hang: worker summed {d}\n", .{sum});
    done.store(1, .release);
}

fn produce(v: u32) void {
    job = v;
    ready.store(1, .release);
    _ = linux.futex_3arg(&ready.raw, .{ .cmd = .WAKE, .private = true }, 1);
    // wait for the worker to take it
    while (ready.load(.acquire) != 0) std.atomic.spinLoopHint();
}

/// With ATTACH=1 in the environment, let any process of this user attach a debugger to us: this machine's Yama setting
/// (kernel.yama.ptrace_scope = 1) otherwise allows only a parent to do that. See section 29.7.
fn allowAttach(init: std.process.Init) void {
    if (init.environ_map.get("ATTACH") != null)
        _ = linux.prctl(@intFromEnum(linux.PR.SET_PTRACER), linux.PR.SET_PTRACER_ANY, 0, 0, 0);
}

pub fn main(init: std.process.Init) !void {
    allowAttach(init);
    const t = try std.Thread.spawn(.{}, worker, .{});
    produce(10);
    produce(20);
    produce(30);
    t.join();
    std.debug.print("hang: finished\n", .{});
}
