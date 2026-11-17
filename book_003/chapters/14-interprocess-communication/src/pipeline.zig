//! pipeline CMD ARGS... -- CMD ARGS... [-- ...]: what a shell does for `cmd1 | cmd2 | cmd3`.
//! One pipe between each pair of stages; each stage is a forked child whose stdin/stdout are dup2'ed onto the pipe ends
//! and which then execve's the program. The parent closes every pipe end (otherwise nobody ever sees end of file),
//! waits for all stages and exits with the status of the last one.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

const max_stages = 8;
const max_args = 16;
const Argv = [max_args + 1]?[*:0]const u8;

/// The path of a program: used as is if it contains a '/', else the first executable file in PATH.
fn findExe(path_env: []const u8, name: [:0]const u8, buf: *[512:0]u8) ?[*:0]const u8 {
    if (std.mem.indexOfScalar(u8, name, '/') != null) return name.ptr;
    var dirs = std.mem.splitScalar(u8, path_env, ':');
    while (dirs.next()) |dir| {
        const p = std.mem.printSentinel(buf, "{s}/{s}", .{ if (dir.len == 0) "." else dir, name }, 0) catch continue;
        if (linux.errno(linux.access(p.ptr, linux.X_OK)) == .SUCCESS) return p.ptr;
    }
    return null;
}

pub fn main(init: std.process.Init) !void {
    var argv: [max_stages]Argv = undefined;
    var n_stages: usize = 0;
    var k: usize = 0;
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| {
        if (std.mem.eql(u8, a, "--")) {
            argv[n_stages][k] = null;
            n_stages += 1;
            k = 0;
            continue;
        }
        if (n_stages == max_stages or k == max_args) sys.exit(2);
        argv[n_stages][k] = a.ptr;
        k += 1;
    }
    if (k == 0) sys.exit(2);
    argv[n_stages][k] = null;
    n_stages += 1;

    var pipes: [max_stages - 1][2]i32 = undefined;
    for (0..n_stages - 1) |i| pipes[i] = try sys.pipe();
    const path_env = init.minimal.environ.getPosix("PATH") orelse "/usr/bin:/bin";
    var pids: [max_stages]i32 = undefined;
    for (0..n_stages) |i| {
        pids[i] = try sys.fork();
        if (pids[i] != 0) continue;
        // ---- child: connect stdin and stdout, then become the program
        if (i > 0) _ = linux.dup2(pipes[i - 1][0], 0);
        if (i + 1 < n_stages) _ = linux.dup2(pipes[i][1], 1);
        var buf: [512:0]u8 = undefined;
        const exe = findExe(path_env, std.mem.span(argv[i][0].?), &buf) orelse {
            sys.eprint("pipeline: {s}: not found\n", .{argv[i][0].?});
            sys.exit(127);
        };
        const envp = init.minimal.environ.block.slice.ptr;
        const rc = linux.execve(exe, @ptrCast(&argv[i]), envp);
        _ = sys.check(rc) catch {};
        sys.eprint("pipeline: {s}: exec failed ({s})\n", .{ argv[i][0].?, sys.errName() });
        sys.exit(126);
    }
    for (pipes[0 .. n_stages - 1]) |p| {
        sys.close(p[0]);
        sys.close(p[1]);
    }
    var last: u8 = 0;
    for (pids[0..n_stages], 0..) |pid, i| {
        const st = try sys.waitFor(pid);
        if (i + 1 == n_stages) last = sys.exitCode(st) orelse 128 + @as(u8, @intCast(st & 0x7f));
    }
    sys.exit(last);
}
