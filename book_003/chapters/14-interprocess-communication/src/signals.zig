//! Signals: small asynchronous notifications. Four experiments:
//! 1 and 2: standard signals coalesce, real-time signals queue (read through signalfd);
//! 3: a signal interrupts a blocked system call (EINTR) unless the handler was installed with SA_RESTART;
//! 4: a child's death arrives as SIGCHLD, and two deaths may arrive as one signal.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

const RT: linux.SIG = @enumFromInt(40); // a real-time signal (numbers 32 to 64)
const SI_QUEUE: i32 = -1;

var hits: u32 = 0;

fn onSignal(sig: linux.SIG) callconv(.c) void {
    _ = sig;
    _ = @atomicRmw(u32, &hits, .Add, 1, .monotonic); // the only thing a handler may safely do: touch an atomic
}

fn block(sigs: []const linux.SIG) linux.sigset_t {
    var set = linux.sigemptyset();
    for (sigs) |s| linux.sigaddset(&set, s);
    _ = linux.sigprocmask(linux.SIG.BLOCK, &set, null);
    return set;
}

/// sigqueue(3): send a signal with an integer attached.
fn sigqueue(pid: i32, sig: linux.SIG, value: i32) void {
    var info: [128]u8 align(8) = @splat(0);
    std.mem.writeInt(i32, info[0..4], @intCast(@backingInt(sig)), .little); // si_signo
    std.mem.writeInt(i32, info[8..12], SI_QUEUE, .little); // si_code
    std.mem.writeInt(i32, info[16..20], sys.getpid(), .little); // si_pid
    std.mem.writeInt(u32, info[20..24], linux.getuid(), .little); // si_uid
    std.mem.writeInt(i32, info[24..28], value, .little); // si_value
    _ = linux.syscall3(.rt_sigqueueinfo, @intCast(pid), @backingInt(sig), @intFromPtr(&info));
}

fn drain(sfd: i32, out: *[16]linux.signalfd_siginfo) usize {
    var n: usize = 0;
    while (n < out.len) {
        const rc = linux.read(sfd, @ptrCast(&out[n]), @sizeOf(linux.signalfd_siginfo));
        if (linux.errno(rc) != .SUCCESS) break; // EAGAIN: nothing more is pending
        n += 1;
    }
    return n;
}

fn coalescing() !void {
    const set = block(&.{ .USR1, RT });
    const sfd: i32 = @intCast(try sys.check(linux.signalfd(-1, &set, linux.SFD.CLOEXEC | linux.SFD.NONBLOCK)));
    const me = sys.getpid();
    for (0..3) |_| _ = linux.kill(me, .USR1);
    for ([_]i32{ 10, 20, 30 }) |v| sigqueue(me, RT, v);
    var got: [16]linux.signalfd_siginfo = undefined;
    const n = drain(sfd, &got);
    var usr1: u32 = 0;
    var rt: u32 = 0;
    var values: [3]i32 = @splat(0);
    for (got[0..n]) |si| {
        if (si.signo == @backingInt(linux.SIG.USR1)) usr1 += 1;
        if (si.signo == @backingInt(RT)) {
            if (rt < 3) values[rt] = si.int;
            rt += 1;
        }
    }
    sys.print("SIGUSR1: sent 3 times, delivered {d} time\n", .{usr1});
    sys.print("signal {d} (real-time): sent 3 times, delivered {d} times, values {d} {d} {d}\n", .{ @backingInt(RT), rt, values[0], values[1], values[2] });
    sys.close(sfd);
}

fn interrupted() !void {
    for ([_]bool{ false, true }) |restart| {
        @atomicStore(u32, &hits, 0, .monotonic);
        const act: linux.Sigaction = .{
            .handler = .{ .handler = onSignal },
            .mask = linux.sigemptyset(),
            .flags = if (restart) linux.SA.RESTART else 0,
        };
        _ = linux.sigaction(.USR2, &act, null);
        const fds = try sys.pipe();
        const parent = sys.getpid();
        const pid = try sys.fork();
        if (pid == 0) {
            sys.sleepMs(50);
            _ = linux.kill(parent, .USR2); // the parent is blocked in read(2)
            sys.sleepMs(50);
            _ = sys.write(fds[1], "z") catch {};
            sys.exit(0);
        }
        var buf: [4]u8 = undefined;
        const rc = linux.read(fds[0], &buf, buf.len); // the raw call: sys.read would quietly retry on EINTR
        const h = @atomicLoad(u32, &hits, .monotonic);
        if (linux.errno(rc) == .SUCCESS) {
            sys.print("SA_RESTART: read returned {d} byte(s) after the handler ran {d} time(s)\n", .{ rc, h });
        } else {
            sys.print("no SA_RESTART: read failed with {s}, the handler ran {d} time(s)\n", .{ @tagName(linux.errno(rc)), h });
        }
        _ = try sys.waitFor(pid);
        sys.close(fds[0]);
        sys.close(fds[1]);
    }
}

fn children() !void {
    const set = block(&.{.CHLD});
    const sfd: i32 = @intCast(try sys.check(linux.signalfd(-1, &set, linux.SFD.CLOEXEC | linux.SFD.NONBLOCK)));
    const a = try sys.fork();
    if (a == 0) sys.exit(3);
    const b = try sys.fork();
    if (b == 0) {
        sys.sleepMs(50);
        _ = linux.kill(sys.getpid(), .KILL);
        sys.exit(0);
    }
    sys.sleepMs(150); // let both children die before we look: the two SIGCHLDs are pending together
    var reaped: u32 = 0;
    var status_a: u32 = 0;
    var status_b: u32 = 0;
    var signals: u32 = 0;
    while (reaped < 2) {
        _ = try sys.pollIn(sfd, 2000);
        var got: [16]linux.signalfd_siginfo = undefined;
        signals += @intCast(drain(sfd, &got));
        // A SIGCHLD means "at least one child changed state": reap in a loop until wait4 says there is no more.
        while (true) {
            var st: i32 = 0;
            const rc = linux.wait4(-1, &st, linux.W.NOHANG, null);
            if (linux.errno(rc) != .SUCCESS or rc == 0) break;
            if (@as(i32, @intCast(rc)) == a) status_a = @bitCast(st) else status_b = @bitCast(st);
            reaped += 1;
        }
    }
    sys.print("child A: exited={}, exit status {d}\n", .{ linux.W.IFEXITED(status_a), linux.W.EXITSTATUS(status_a) });
    sys.print("child B: signaled={}, signal {d} (SIGKILL)\n", .{ linux.W.IFSIGNALED(status_b), @backingInt(linux.W.TERMSIG(status_b)) });
    sys.print("2 children died, SIGCHLD delivered {d} time, wait4(WNOHANG) reaped {d}\n", .{ signals, reaped });
    sys.close(sfd);
}

pub fn main() !void {
    try coalescing();
    try interrupted();
    try children();
}
