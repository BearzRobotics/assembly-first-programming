//! family: make a small family of processes and look at it with `pinspect --tree` at each step.
//! Shows fork, the zombie (exited, not yet waited for), an orphan adopted by a subreaper, and wait4.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;
const procfs = lib.procfs;
const launcher = lib.launcher;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    // Become the "subreaper" of our descendants: when a process's parent dies, the nearest subreaper above it adopts it
    // (normally that is init, pid 1, or the user's systemd). Here it is us, so the output does not depend on the machine.
    _ = try sys.check(linux.prctl(@intFromEnum(linux.PR.SET_CHILD_SUBREAPER), 1, 0, 0, 0));

    // Two gates. A child blocks reading its gate; when the parent closes the write end, read returns 0 and the child may exit.
    var gate_a: [2]i32 = undefined;
    var gate_b: [2]i32 = undefined;
    _ = try sys.check(linux.pipe2(&gate_a, .{}));
    _ = try sys.check(linux.pipe2(&gate_b, .{}));

    const a: linux.pid_t = @intCast(try sys.check(linux.fork()));
    if (a == 0) {
        // child A: close the write ends (so only the parent holds them), make a child of its own, then wait for gate A
        _ = linux.close(gate_a[1]);
        _ = linux.close(gate_b[1]);
        const a1 = linux.fork();
        if (a1 == 0) {
            _ = linux.close(gate_a[0]);
            blockOn(gate_b[0]);
            linux.exit_group(0);
        }
        _ = linux.close(gate_b[0]);
        blockOn(gate_a[0]);
        linux.exit_group(0); // exits WITHOUT waiting for A1
    }
    _ = linux.close(gate_a[0]);
    _ = linux.close(gate_b[0]);

    // A1's pid: the kernel lists a process's children in /proc/PID/task/PID/children
    var a_text: [16]u8 = undefined;
    const at = try std.fmt.bufPrint(&a_text, "{d}", .{a});
    const a1 = try firstChild(at);
    var a1_text: [16]u8 = undefined;
    const a1t = try std.fmt.bufPrint(&a1_text, "{d}", .{a1});
    try waitState(at, 'S');
    try waitState(a1t, 'S');

    var self_text: [16]u8 = undefined;
    const me = try std.fmt.bufPrint(&self_text, "{d}", .{linux.getpid()});

    try out.print("1. we forked A; A forked A1; both are asleep in read()\n", .{});
    try tree(gpa, out, me);

    _ = linux.close(gate_a[1]); // A may exit now. We do not wait for it yet.
    try waitState(at, 'Z');
    try out.print("2. A has exited but we have not called wait: A is a zombie; A1 was adopted by us\n", .{});
    try tree(gpa, out, me);

    var status: i32 = 0;
    _ = try sys.check(linux.wait4(a, &status, 0, null));
    try out.print("3. wait4(A) returned: exited={}, status {d}; the zombie is gone\n", .{ linux.W.IFEXITED(@bitCast(status)), linux.W.EXITSTATUS(@bitCast(status)) });
    try tree(gpa, out, me);

    _ = linux.close(gate_b[1]);
    try waitState(a1t, 'Z');
    _ = try sys.check(linux.wait4(a1, &status, 0, null));
    try out.print("4. wait4(A1) returned: exited={}, status {d}; no children left\n", .{ linux.W.IFEXITED(@bitCast(status)), linux.W.EXITSTATUS(@bitCast(status)) });
    const r = linux.wait4(-1, &status, 0, null);
    try out.print("   wait4(-1) now fails with {s}\n", .{@tagName(linux.errno(r))});
}

fn blockOn(fd: i32) void {
    var b: [1]u8 = undefined;
    _ = linux.read(fd, &b, 1);
}

fn firstChild(pid_text: []const u8) !i32 {
    var path: [64:0]u8 = undefined;
    const p = try std.fmt.bufPrintSentinel(&path, "/proc/{s}/task/{s}/children", .{ pid_text, pid_text }, 0);
    var tries: usize = 0;
    while (tries < 600) : (tries += 1) {
        var buf: [128]u8 = undefined;
        const s = try sys.readFile(p, &buf);
        var it = std.mem.tokenizeScalar(u8, s, ' ');
        if (it.next()) |tok| return std.fmt.parseInt(i32, std.mem.trim(u8, tok, "\n"), 10);
        sleepMs(5);
    }
    return error.NoChild;
}

/// Wait (polling /proc, at most three seconds) until the process is in state `want`.
fn waitState(pid_text: []const u8, want: u8) !void {
    var tries: usize = 0;
    while (tries < 600) : (tries += 1) {
        const s = try procfs.readStat(pid_text);
        if (s.state == want) return;
        sleepMs(5);
    }
    return error.StateTimeout;
}

fn sleepMs(ms: isize) void {
    const ts = linux.timespec{ .sec = 0, .nsec = ms * 1_000_000 };
    _ = linux.nanosleep(&ts, null);
}

/// Run `pinspect --tree PID --no-pids` (the program next to us) and show its output indented.
fn tree(gpa: std.mem.Allocator, out: *std.Io.Writer, pid_text: []const u8) !void {
    var exe_buf: [512]u8 = undefined;
    const n = try sys.check(linux.readlink("/proc/self/exe", &exe_buf, exe_buf.len));
    const dir = std.fs.path.dirname(exe_buf[0..n]) orelse ".";
    const exe = try std.fmt.allocPrintSentinel(gpa, "{s}/pinspect", .{dir}, 0);
    defer gpa.free(exe);
    const pid_z = try gpa.dupeSentinel(u8, pid_text, 0);
    defer gpa.free(pid_z);
    const r = try launcher.run(gpa, &.{ exe, "--tree", pid_z, "--no-pids" }, &.{}, .{ .timeout_ms = 5000 });
    defer r.deinit(gpa);
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, r.output, "\n"), '\n');
    while (lines.next()) |l| try out.print("   {s}\n", .{l});
}
