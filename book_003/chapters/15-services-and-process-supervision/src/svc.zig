//! svc: small programs that behave like services, for the supervisor's labs and tests. Every line goes out with one write(2),
//! so the supervisor sees it at once.
//!   svc tick NAME COUNT MS    print "NAME tick i" COUNT times, MS apart, then exit 0
//!   svc exit CODE             print a line and exit with CODE
//!   svc crash CODE MS         print a line, run MS milliseconds, then exit with CODE
//!   svc serve NAME            print "NAME ready", then wait; on SIGTERM clean up (20 ms) and exit 0
//!   svc stubborn NAME         ignore SIGTERM and wait for ever (only SIGKILL stops it)
//!   svc noisy                 one line on standard output, one on standard error
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

fn num(s: []const u8) u32 {
    return std.fmt.parseInt(u32, s, 10) catch sys.exit(2);
}

fn waitForever() noreturn {
    while (true) sys.sleepMs(1000);
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const mode = it.next() orelse sys.exit(2);
    const a1 = it.next() orelse "";
    const a2 = it.next() orelse "";
    const a3 = it.next() orelse "";
    if (std.mem.eql(u8, mode, "tick")) {
        for (0..num(a2)) |i| {
            sys.print("{s} tick {d}\n", .{ a1, i + 1 });
            sys.sleepMs(num(a3));
        }
        sys.exit(0);
    } else if (std.mem.eql(u8, mode, "exit")) {
        sys.print("exiting with {s}\n", .{a1});
        sys.exit(@intCast(num(a1)));
    } else if (std.mem.eql(u8, mode, "crash")) {
        sys.print("starting, will exit with {s} after {s} ms\n", .{ a1, a2 });
        sys.sleepMs(num(a2));
        sys.exit(@intCast(num(a1)));
    } else if (std.mem.eql(u8, mode, "serve")) {
        var set = linux.sigemptyset();
        linux.sigaddset(&set, .TERM);
        _ = linux.sigprocmask(linux.SIG.BLOCK, &set, null);
        const sfd: i32 = @intCast(try sys.check(linux.signalfd(-1, &set, linux.SFD.CLOEXEC)));
        sys.print("{s} ready\n", .{a1});
        var si: linux.signalfd_siginfo = undefined;
        _ = linux.read(sfd, @ptrCast(&si), @sizeOf(linux.signalfd_siginfo)); // blocks until SIGTERM
        sys.print("{s}: got SIGTERM, cleaning up\n", .{a1});
        sys.sleepMs(20);
        sys.exit(0);
    } else if (std.mem.eql(u8, mode, "stubborn")) {
        const ign: linux.Sigaction = .{ .handler = .{ .handler = linux.SIG.IGN }, .mask = linux.sigemptyset(), .flags = 0 };
        _ = linux.sigaction(.TERM, &ign, null);
        sys.print("{s}: ignoring SIGTERM\n", .{a1});
        waitForever();
    } else if (std.mem.eql(u8, mode, "noisy")) {
        sys.print("this goes to standard output\n", .{});
        sys.eprint("this goes to standard error\n", .{});
        sys.exit(0);
    }
    sys.exit(2);
}
