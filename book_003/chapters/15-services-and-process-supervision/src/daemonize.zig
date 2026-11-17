//! The classic way to become a daemon, as a small program that reports what it ended up as.
//!   daemonize PIDFILE LOGFILE
//! The original process returns at once. The daemon writes PIDFILE, writes a few facts about itself to LOGFILE, and then
//! stays alive until PIDFILE is removed (so that a script can look at it with ps).
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

/// The fields of /proc/PID/stat that matter here (man 5 proc): session id and controlling terminal.
const Stat = struct { ppid: i32, pgrp: i32, session: i32, tty_nr: i32 };

fn selfStat() !Stat {
    const fd: i32 = @intCast(try sys.check(linux.open("/proc/self/stat", .{ .CLOEXEC = true }, 0)));
    defer sys.close(fd);
    var buf: [512]u8 = undefined;
    const n = try sys.read(fd, &buf);
    // "pid (comm) state ppid pgrp session tty_nr ...": the command name may contain spaces and ')', so cut after the LAST ')'
    const close = std.mem.lastIndexOfScalar(u8, buf[0..n], ')').?;
    var it = std.mem.tokenizeScalar(u8, buf[close + 1 .. n], ' ');
    _ = it.next(); // state
    const ppid = try std.fmt.parseInt(i32, it.next().?, 10);
    const pgrp = try std.fmt.parseInt(i32, it.next().?, 10);
    const session = try std.fmt.parseInt(i32, it.next().?, 10);
    const tty = try std.fmt.parseInt(i32, it.next().?, 10);
    return .{ .ppid = ppid, .pgrp = pgrp, .session = session, .tty_nr = tty };
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const pidfile = it.next() orelse sys.exit(2);
    const logfile = it.next() orelse sys.exit(2);

    // 1. fork; the parent exits. The shell sees the command finish; the child is not a process group leader,
    //    which setsid needs (setsid fails with EPERM for a group leader).
    if (try sys.fork() != 0) sys.exit(0);
    // 2. a new session, with no controlling terminal: a Ctrl-C or a closed terminal can no longer reach us
    _ = try sys.check(linux.setsid());
    // 3. fork again; the first child exits. The daemon is no longer a session leader, so it can never acquire a terminal
    //    by opening one.
    if (try sys.fork() != 0) sys.exit(0);
    // 4. a directory that cannot be unmounted, a known umask, and the standard streams somewhere harmless
    _ = linux.chdir("/");
    _ = linux.syscall1(.umask, 0);
    const null_fd: i32 = @intCast(try sys.check(linux.open("/dev/null", .{ .ACCMODE = .RDWR }, 0)));
    const log: i32 = @intCast(try sys.check(linux.open(logfile.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o600)));
    _ = linux.dup2(null_fd, 0);
    _ = linux.dup2(log, 1);
    _ = linux.dup2(log, 2);

    const st = try selfStat();
    const pid = sys.getpid();
    sys.print("daemon: session leader: {}\n", .{st.session == pid});
    sys.print("daemon: own process group leader: {}\n", .{st.pgrp == pid});
    sys.print("daemon: session id is the pid of the first child, not ours: {}\n", .{st.session != pid and st.session > 1});
    sys.print("daemon: controlling terminal (tty_nr): {d}\n", .{st.tty_nr});
    var cwd: [64]u8 = undefined;
    const rc = linux.getcwd(&cwd, cwd.len);
    sys.print("daemon: working directory: {s}\n", .{if (linux.errno(rc) == .SUCCESS) std.mem.sliceTo(&cwd, 0) else "?"});

    var pidtxt: [32]u8 = undefined;
    const txt = try std.fmt.bufPrint(&pidtxt, "{d}\n", .{pid});
    const pf: i32 = @intCast(try sys.check(linux.open(pidfile.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o644)));
    _ = try sys.write(pf, txt);
    sys.close(pf);

    // stay alive until the pid file is removed (at most 10 s)
    for (0..500) |_| {
        if (linux.errno(linux.access(pidfile.ptr, linux.F_OK)) != .SUCCESS) break;
        sys.sleepMs(20);
    }
    sys.print("daemon: pid file gone, exiting\n", .{});
}
