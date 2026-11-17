//! sched_demo: what a process can learn and change about how it is scheduled, without privilege.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;

fn ctxSwitches() linux.rusage {
    var ru: linux.rusage = undefined;
    _ = linux.getrusage(linux.rusage.SELF, &ru);
    return ru;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    // 1. policy and priority: an ordinary process is SCHED_OTHER with static priority 0; "nice" (-20..19) is the knob
    const policy = linux.sched_getscheduler(0);
    const prio_max_fifo = linux.sched_get_priority_max(.{ .mode = .FIFO });
    try out.print("1. policy {d} (0 is SCHED_OTHER); the real-time policies have priorities up to {d}\n", .{ policy, prio_max_fifo });

    // 2. nice: the kernel returns 20 - nice from getpriority (so it never returns a negative number). Raising nice is always
    //    allowed; lowering it again is not (that would be a way to take CPU time from others).
    const before: usize = 20 -% linux.syscall2(.getpriority, 0, 0);
    _ = try sys.check(linux.syscall3(.setpriority, 0, 0, before + 1));
    const after: usize = 20 -% linux.syscall2(.getpriority, 0, 0);
    const lower = linux.errno(linux.syscall3(.setpriority, 0, 0, before));
    try out.print("2. nice raised by one: {}; setting it back fails with {s} (only privileged processes may lower it)\n", .{ after == before + 1, @tagName(lower) });

    // 3. a real-time policy needs privilege (CAP_SYS_NICE) or an rlimit
    const param: linux.sched_param = .{ .priority = 1 };
    const rt = linux.errno(linux.sched_setscheduler(0, .{ .mode = .FIFO }, &param));
    try out.print("3. sched_setscheduler(SCHED_FIFO) -> {s}\n", .{@tagName(rt)});

    // 4. context switches: every time we sleep we give the CPU up voluntarily
    const a = ctxSwitches();
    for (0..5) |_| {
        const ts = linux.timespec{ .sec = 0, .nsec = 2_000_000 };
        _ = linux.nanosleep(&ts, null);
    }
    const b = ctxSwitches();
    try out.print("4. five sleeps of 2 ms cost at least five voluntary context switches: {}\n", .{b.nvcsw - a.nvcsw >= 5});

    // 5. how many CPUs may we run on?
    var set: linux.cpu_set_t = undefined;
    _ = try sys.check(linux.sched_getaffinity(0, @sizeOf(linux.cpu_set_t), &set));
    var n: usize = 0;
    for (set) |word| n += @popCount(word);
    try out.print("5. allowed to run on at least one CPU: {}\n", .{n >= 1});
}
