//! How fast is each mechanism? A parent and a child bounce one byte back and forth N times.
//! The numbers depend on the machine and its load: they are for comparing the mechanisms with each other, not to quote.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

const rounds = 20_000;

fn nowNs() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(linux.CLOCK.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}

fn report(name: []const u8, t0: u64) void {
    sys.print("{s:<26} {d:>7} ns per round trip\n", .{ name, (nowNs() - t0) / rounds });
}

fn byteByte(rd: i32, wr: i32, first: bool) void {
    var b: [1]u8 = .{'x'};
    for (0..rounds) |_| {
        if (first) {
            _ = sys.write(wr, &b) catch sys.exit(1);
            _ = sys.read(rd, &b) catch sys.exit(1);
        } else {
            _ = sys.read(rd, &b) catch sys.exit(1);
            _ = sys.write(wr, &b) catch sys.exit(1);
        }
    }
}

fn twoPipes() !void {
    const a = try sys.pipe(); // parent -> child
    const b = try sys.pipe(); // child -> parent
    const t0 = nowNs();
    const pid = try sys.fork();
    if (pid == 0) {
        byteByte(a[0], b[1], false);
        sys.exit(0);
    }
    byteByte(b[0], a[1], true);
    _ = try sys.waitFor(pid);
    report("two pipes", t0);
}

fn socketPair(kind: u32, name: []const u8) !void {
    var sp: [2]i32 = undefined;
    _ = try sys.check(linux.socketpair(linux.AF.UNIX, kind, 0, &sp));
    const t0 = nowNs();
    const pid = try sys.fork();
    if (pid == 0) {
        byteByte(sp[1], sp[1], false);
        sys.exit(0);
    }
    byteByte(sp[0], sp[0], true);
    _ = try sys.waitFor(pid);
    report(name, t0);
}

fn eventfds() !void {
    const a: i32 = @intCast(try sys.check(linux.eventfd(0, 0)));
    const b: i32 = @intCast(try sys.check(linux.eventfd(0, 0)));
    const t0 = nowNs();
    const pid = try sys.fork();
    var v: u64 = 1;
    if (pid == 0) {
        for (0..rounds) |_| {
            _ = linux.read(a, @ptrCast(&v), 8);
            v = 1;
            _ = linux.write(b, @ptrCast(&v), 8);
        }
        sys.exit(0);
    }
    for (0..rounds) |_| {
        v = 1;
        _ = linux.write(a, @ptrCast(&v), 8);
        _ = linux.read(b, @ptrCast(&v), 8);
    }
    _ = try sys.waitFor(pid);
    report("two eventfds", t0);
}

fn turnTaking(turn: *u32, mine: u32) void {
    for (0..rounds) |_| {
        while (@atomicLoad(u32, turn, .acquire) != mine) _ = linux.futex_4arg(turn, .{ .cmd = .WAIT, .private = false }, 1 - mine, null);
        @atomicStore(u32, turn, 1 - mine, .release);
        _ = linux.futex_3arg(turn, .{ .cmd = .WAKE, .private = false }, 1);
    }
}

fn futexPair() !void {
    const fd: i32 = @intCast(try sys.check(linux.memfd_create("bench", linux.MFD.CLOEXEC)));
    _ = try sys.check(linux.ftruncate(fd, 4096));
    const addr = try sys.check(linux.mmap(null, 4096, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, fd, 0));
    const turn: *u32 = @ptrFromInt(addr);
    turn.* = 0;
    const t0 = nowNs();
    const pid = try sys.fork();
    if (pid == 0) {
        turnTaking(turn, 1);
        sys.exit(0);
    }
    turnTaking(turn, 0);
    _ = try sys.waitFor(pid);
    report("shared memory + futex", t0);
}

pub fn main() !void {
    try twoPipes();
    try socketPair(linux.SOCK.STREAM, "UNIX stream socketpair");
    try socketPair(linux.SOCK.DGRAM, "UNIX datagram socketpair");
    try eventfds();
    try futexPair();
}
