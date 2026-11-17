//! Documentation exercise: the prctl(2) claims about PR_SET_NO_NEW_PRIVS, tested.
//!   1. it can be set;  2. it cannot be cleared;  3. a child inherits it;  4. it survives execve (the exec'd program sees it).
const std = @import("std");
const linux = std.os.linux;
const NNP = @intFromEnum(linux.PR.SET_NO_NEW_PRIVS);
const GET = @intFromEnum(linux.PR.GET_NO_NEW_PRIVS);

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &obuf);
    const out = &w.interface;
    try out.print("before: GET_NO_NEW_PRIVS = {d}\n", .{linux.prctl(GET, 0, 0, 0, 0)});
    try out.print("set to 1: {s}\n", .{@tagName(linux.errno(linux.prctl(NNP, 1, 0, 0, 0)))});
    try out.print("after: GET_NO_NEW_PRIVS = {d}\n", .{linux.prctl(GET, 0, 0, 0, 0)});
    try out.print("set to 0 again: {s}\n", .{@tagName(linux.errno(linux.prctl(NNP, 0, 0, 0, 0)))});
    try out.print("still: GET_NO_NEW_PRIVS = {d}\n", .{linux.prctl(GET, 0, 0, 0, 0)});
    try out.flush();
    const pid = linux.fork();
    if (pid == 0) {
        const argv = [_:null]?[*:0]const u8{ "grep", "NoNewPrivs", "/proc/self/status", null };
        const envp = [_:null]?[*:0]const u8{null};
        _ = linux.execve("/usr/bin/grep", &argv, &envp);
        linux.exit_group(127);
    }
    var status: i32 = 0;
    _ = linux.wait4(@intCast(pid), &status, 0, null);
}
