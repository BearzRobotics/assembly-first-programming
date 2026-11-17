//! Exercise 1: run a program and say how it ended. `ex1_childstat /bin/sh -c 'exit 7'`
const std = @import("std");
const sys = @import("sys");
const linux = sys.linux;

pub fn main(init: std.process.Init) !void {
    var argv: [17]?[*:0]const u8 = @splat(null);
    var n: usize = 0;
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| {
        if (n == 16) sys.exit(2);
        argv[n] = a.ptr;
        n += 1;
    }
    if (n == 0) sys.exit(2);
    const pid = try sys.fork();
    if (pid == 0) {
        _ = linux.execve(argv[0].?, @ptrCast(&argv), init.minimal.environ.block.slice.ptr);
        sys.eprint("exec failed\n", .{});
        sys.exit(127);
    }
    var st: i32 = 0;
    _ = try sys.check(linux.wait4(pid, &st, 0, null));
    const status: u32 = @bitCast(st);
    if (linux.W.IFEXITED(status)) {
        sys.print("exited with status {d}\n", .{linux.W.EXITSTATUS(status)});
    } else if (linux.W.IFSIGNALED(status)) {
        sys.print("killed by signal {d}\n", .{@backingInt(linux.W.TERMSIG(status))});
    } else {
        sys.print("something else: raw status {x}\n", .{status}); // stopped or continued: only with WUNTRACED / WCONTINUED
    }
}
