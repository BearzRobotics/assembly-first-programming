//! Start a program, capture what it prints, wait for it, say how it ended. fork + execve + pipe + poll + wait4, no libc.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys.zig");

pub const Outcome = union(enum) {
    exited: u8, // the program called exit(n)
    signaled: u32, // the kernel ended it with this signal number
    timed_out, // we killed it (SIGKILL) because the deadline passed
};

pub const Result = struct {
    outcome: Outcome,
    output: []u8, // what the child wrote to standard output (and standard error, merged), owned by the caller

    pub fn deinit(r: Result, gpa: std.mem.Allocator) void {
        gpa.free(r.output);
    }
};

pub const Options = struct {
    timeout_ms: ?u32 = null,
    max_output: usize = 1 << 20,
};

/// `argv[0]` must be a path (no PATH search here: see `resolve`). `envp` is the environment the child gets.
pub fn run(
    gpa: std.mem.Allocator,
    argv: []const [:0]const u8,
    envp: []const [:0]const u8,
    opts: Options,
) !Result {
    // 1. build the NULL-terminated pointer arrays execve wants, BEFORE fork: the child must not allocate
    const c_argv = try gpa.alloc(?[*:0]const u8, argv.len + 1);
    defer gpa.free(c_argv);
    for (argv, 0..) |a, i| c_argv[i] = a.ptr;
    c_argv[argv.len] = null;
    const c_envp = try gpa.alloc(?[*:0]const u8, envp.len + 1);
    defer gpa.free(c_envp);
    for (envp, 0..) |e, i| c_envp[i] = e.ptr;
    c_envp[envp.len] = null;

    // 2. a pipe: the child writes into fds[1], we read from fds[0]. CLOEXEC so it does not leak into the program.
    var fds: [2]i32 = undefined;
    _ = try sys.check(linux.pipe2(&fds, .{ .CLOEXEC = true }));
    errdefer {
        _ = linux.close(fds[0]);
        _ = linux.close(fds[1]);
    }

    // 3. fork: from here on there are two processes running this same code; fork returns 0 in the child
    const pid_raw = try sys.check(linux.fork());
    if (pid_raw == 0) {
        // child: make the pipe its standard output and standard error (dup2 clears CLOEXEC on the copy), then become the program
        _ = linux.dup2(fds[1], 1);
        _ = linux.dup2(fds[1], 2);
        _ = linux.execve(argv[0].ptr, @ptrCast(c_argv.ptr), @ptrCast(c_envp.ptr));
        linux.exit_group(127); // execve only returns when it failed; 127 is the shell's "command not found"
    }
    const pid: linux.pid_t = @intCast(pid_raw);
    _ = linux.close(fds[1]); // parent: if we kept the write end open we would never see end-of-file

    // 4. read until end-of-file (every holder of the write end is gone: the child exited), or until the deadline
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    const start = sys.nowMs();
    var timed_out = false;
    var chunk: [4096]u8 = undefined;
    while (true) {
        var wait_ms: i32 = -1;
        if (opts.timeout_ms) |limit| {
            const used = sys.nowMs() - start;
            if (used >= limit) {
                timed_out = true;
                break;
            }
            wait_ms = @intCast(limit - used);
        }
        var pfd = [1]linux.pollfd{.{ .fd = fds[0], .events = linux.POLL.IN, .revents = 0 }};
        const ready = try sys.check(linux.poll(&pfd, 1, wait_ms));
        if (ready == 0) continue; // timed out: the check at the top of the loop decides
        const n = try sys.check(linux.read(fds[0], &chunk, chunk.len));
        if (n == 0) break;
        if (out.items.len + n > opts.max_output) return error.OutputTooLarge;
        try out.appendSlice(gpa, chunk[0..n]);
    }
    _ = linux.close(fds[0]);
    if (timed_out) _ = linux.kill(pid, .KILL);

    // 5. collect the exit status (otherwise the child stays a zombie)
    var status: i32 = 0;
    _ = try sys.check(linux.wait4(pid, &status, 0, null));
    const s: u32 = @bitCast(status);
    const outcome: Outcome = if (timed_out)
        .timed_out
    else if (linux.W.IFEXITED(s))
        .{ .exited = linux.W.EXITSTATUS(s) }
    else
        .{ .signaled = @intFromEnum(linux.W.TERMSIG(s)) };
    return .{ .outcome = outcome, .output = try out.toOwnedSlice(gpa) };
}

/// Find `name` in the colon-separated `path` list (what the shell does before it execs). Returns an owned, NUL-terminated path.
pub fn resolve(gpa: std.mem.Allocator, name: []const u8, path: []const u8) !?[:0]u8 {
    if (std.mem.indexOfScalar(u8, name, '/') != null) return try gpa.dupeSentinel(u8, name, 0);
    var it = std.mem.splitScalar(u8, path, ':');
    while (it.next()) |dir| {
        const full = try std.fmt.allocPrintSentinel(gpa, "{s}/{s}", .{ if (dir.len == 0) "." else dir, name }, 0);
        if (linux.errno(linux.access(full.ptr, linux.X_OK)) == .SUCCESS) return full;
        gpa.free(full);
    }
    return null;
}

test "exit status and captured output" {
    const gpa = std.testing.allocator;
    const r = try run(gpa, &.{ "/bin/sh", "-c", "echo hello; echo oops >&2; exit 3" }, &.{}, .{});
    defer r.deinit(gpa);
    try std.testing.expectEqual(Outcome{ .exited = 3 }, r.outcome);
    try std.testing.expectEqualStrings("hello\noops\n", r.output);
}

test "a program killed by a signal" {
    const gpa = std.testing.allocator;
    const r = try run(gpa, &.{ "/bin/sh", "-c", "kill -9 $$" }, &.{}, .{});
    defer r.deinit(gpa);
    try std.testing.expectEqual(Outcome{ .signaled = 9 }, r.outcome);
}

test "the deadline kills a slow program" {
    const gpa = std.testing.allocator;
    const t0 = sys.nowMs();
    const r = try run(gpa, &.{ "/bin/sleep", "20" }, &.{}, .{ .timeout_ms = 150 });
    defer r.deinit(gpa);
    try std.testing.expectEqual(Outcome.timed_out, r.outcome);
    try std.testing.expect(sys.nowMs() - t0 < 5000);
}

test "execve failure shows as exit 127" {
    const gpa = std.testing.allocator;
    const r = try run(gpa, &.{"/no/such/program"}, &.{}, .{});
    defer r.deinit(gpa);
    try std.testing.expectEqual(Outcome{ .exited = 127 }, r.outcome);
}

test "environment reaches the child" {
    const gpa = std.testing.allocator;
    const r = try run(gpa, &.{ "/bin/sh", "-c", "echo $GREETING" }, &.{"GREETING=hi there"}, .{});
    defer r.deinit(gpa);
    try std.testing.expectEqualStrings("hi there\n", r.output);
}

test "resolve searches PATH" {
    const gpa = std.testing.allocator;
    const p = (try resolve(gpa, "sh", "/nonexistent:/bin:/usr/bin")).?;
    defer gpa.free(p);
    try std.testing.expect(std.mem.endsWith(u8, p, "/sh"));
    try std.testing.expect((try resolve(gpa, "no-such-command-xyz", "/bin")) == null);
}
