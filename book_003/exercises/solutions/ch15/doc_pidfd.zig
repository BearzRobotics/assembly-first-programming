//! Documentation exercise: man 2 pidfd_open says a pidfd becomes readable when the process terminates.
const std = @import("std");
const sys = @import("sys");
const linux = sys.linux;

pub fn main() !void {
    const pid = try sys.fork();
    if (pid == 0) {
        sys.sleepMs(150);
        sys.exit(0);
    }
    const pfd: i32 = @intCast(try sys.check(linux.pidfd_open(pid, 0)));
    sys.print("right after the fork, pidfd readable: {}\n", .{try sys.pollIn(pfd, 0)});
    sys.print("within 3 s, pidfd readable: {}\n", .{try sys.pollIn(pfd, 3000)});
    // the child is now a zombie; the pidfd stays readable until we wait for it, and the pid cannot be reused yet
    sys.print("still readable before the wait4: {}\n", .{try sys.pollIn(pfd, 0)});
    _ = try sys.waitFor(pid);
    // a signal through the pidfd to a process that is gone fails cleanly instead of hitting a stranger
    const rc = linux.pidfd_send_signal(pfd, .TERM, null, 0);
    sys.print("pidfd_send_signal after the process is gone: {s}\n", .{@tagName(linux.errno(rc))});
}
