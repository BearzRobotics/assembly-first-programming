//! Exercise 5: the self-pipe trick. A signal handler may call only async-signal-safe functions; print is not one of them,
//! write(2) is. So the handler writes ONE BYTE to a pipe and the main loop, which can do anything, reads the pipe.
const std = @import("std");
const fdpass = @import("fdpass");
const sys = fdpass.sys;
const linux = sys.linux;

var wake_fd: i32 = -1;

fn onUsr1(sig: linux.SIG) callconv(.c) void {
    _ = sig;
    // (A handler that can interrupt code which uses errno should also save and restore errno; with raw system calls
    // there is no errno variable, the error comes back in the result, so there is nothing to save here.)
    _ = linux.write(wake_fd, "!", 1);
}

pub fn main() !void {
    const fds = try sys.pipe();
    wake_fd = fds[1];
    const act: linux.Sigaction = .{ .handler = .{ .handler = onUsr1 }, .mask = linux.sigemptyset(), .flags = linux.SA.RESTART };
    _ = linux.sigaction(.USR1, &act, null);
    const me = sys.getpid();
    const pid = try sys.fork();
    if (pid == 0) {
        for (0..3) |_| {
            sys.sleepMs(30); // spaced out, so that the signals do not coalesce
            _ = linux.kill(me, .USR1);
        }
        sys.exit(0);
    }
    var seen: u32 = 0;
    while (seen < 3) {
        var b: [1]u8 = undefined;
        if ((try sys.read(fds[0], &b)) == 1) {
            seen += 1;
            sys.print("main loop: signal {d} arrived (reported here, not in the handler)\n", .{seen});
        }
    }
    _ = try sys.waitFor(pid);
}
