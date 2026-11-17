//! Exercise 6: a deadlock on purpose, and how /proc shows it. Two threads take two futex mutexes in opposite orders.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const Mutex = lib.futex.Mutex;

var m1: Mutex = .{};
var m2: Mutex = .{};
var tids: [2]std.atomic.Value(i32) = .{ .init(0), .init(0) };

fn sleepMs(ms: isize) void {
    const ts = linux.timespec{ .sec = 0, .nsec = ms * 1_000_000 };
    _ = linux.nanosleep(&ts, null);
}

fn worker(which: usize, first: *Mutex, second: *Mutex) void {
    tids[which].store(linux.gettid(), .release);
    first.lock();
    sleepMs(100); // long enough for the other thread to take ITS first lock
    second.lock(); // never returns
    second.unlock();
    first.unlock();
}

fn read(path: [:0]const u8, buf: []u8) []u8 {
    return lib.sys.readFile(path, buf) catch buf[0..0];
}

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    _ = try std.Thread.spawn(.{}, worker, .{ 0, &m1, &m2 });
    _ = try std.Thread.spawn(.{}, worker, .{ 1, &m2, &m1 });
    sleepMs(500);
    for (tids, 0..) |t, i| {
        var path: [96:0]u8 = undefined;
        var buf: [512]u8 = undefined;
        const tid = t.load(.acquire);
        const stat = read(try std.fmt.bufPrintSentinel(&path, "/proc/self/task/{d}/stat", .{tid}, 0), &buf);
        const close = std.mem.lastIndexOfScalar(u8, stat, ')').?;
        var sbuf: [256]u8 = undefined;
        const sc = read(try std.fmt.bufPrintSentinel(&path, "/proc/self/task/{d}/syscall", .{tid}, 0), &sbuf);
        const nr = std.mem.sliceTo(sc, ' ');
        try out.print("thread {d}: state {c}, in system call {s} (202 is futex)\n", .{ i + 1, stat[close + 2], nr });
    }
    try out.flush();
    linux.exit_group(0); // the deadlocked threads never finish; exit the whole process
}
