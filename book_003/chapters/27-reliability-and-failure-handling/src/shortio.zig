//! shortio: write() and read() do not always move the number of bytes you asked for (section 27.3).
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;
const Writer = std.Io.Writer;

fn say(w: *Writer, comptime fmt: []const u8, args: anytype) void {
    w.print(fmt ++ "\n", args) catch {};
}

fn nonblockingPipe() ![2]sys.Fd {
    var fds: [2]i32 = undefined;
    _ = try sys.check(linux.pipe2(&fds, .{ .NONBLOCK = true, .CLOEXEC = true }));
    return fds;
}

var got_signal: bool = false;
fn onAlarm(_: linux.SIG) callconv(.c) void {
    got_signal = true;
}

const Itimerval = extern struct { interval_sec: i64, interval_usec: i64, value_sec: i64, value_usec: i64 };

fn reader(fd: sys.Fd, total: *usize, sum: *u32) void {
    var buf: [4096]u8 = undefined;
    var crc = std.hash.Crc32.init();
    while (true) {
        const n = sys.read(fd, &buf) catch |e| switch (e) {
            error.WouldBlock => {
                var p = [_]linux.pollfd{.{ .fd = fd, .events = linux.POLL.IN, .revents = 0 }};
                _ = linux.poll(&p, 1, -1);
                continue;
            },
            else => return,
        };
        if (n == 0) break;
        crc.update(buf[0..n]);
        total.* += n;
    }
    sum.* = crc.final();
}

pub fn main(init: std.process.Init) !void {
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const w = &ow.interface;
    const alloc = init.gpa;

    // 1. a write to a pipe that is full of room is still short: it stops where the pipe's buffer ends
    const p = try nonblockingPipe();
    const cap = try sys.check(linux.fcntl(p[0], linux.F.GETPIPE_SZ, 0));
    const big = try alloc.alloc(u8, 1 << 20);
    defer alloc.free(big);
    @memset(big, 'x');
    const n1 = try sys.write(p[1], big);
    say(w, "write of {d} bytes returned {d}; the pipe holds {d}; equal: {}", .{ big.len, n1, cap, n1 == cap });
    // 2. and now the pipe is full: nothing at all fits
    if (sys.write(p[1], "y")) |_| say(w, "second write: accepted", .{}) else |e| say(w, "second write: error.{s}", .{@errorName(e)});

    // 3. PIPE_BUF: up to 4096 bytes a write is all-or-nothing, beyond that it may be cut short
    const q = try nonblockingPipe();
    const fill = try alloc.alloc(u8, cap - 100);
    defer alloc.free(fill);
    @memset(fill, 'f');
    const f1 = try sys.write(q[1], fill);
    say(w, "filled a fresh pipe with {d} of {d} bytes", .{ f1, cap });
    const atomic = sys.write(q[1], big[0..4096]);
    if (atomic) |n| say(w, "write of 4096 into 100 free bytes: returned {d}", .{n}) else |e| say(w, "write of 4096 into 100 free bytes: error.{s} (all or nothing)", .{@errorName(e)});
    const fits = try sys.write(q[1], big[0..100]);
    say(w, "write of 100 into 100 free bytes: returned {d}; the pipe is full now", .{fits});
    var page: [4096]u8 = undefined;
    _ = try sys.read(q[0], &page); // free one 4096-byte buffer
    const partial = try sys.write(q[1], big[0..5000]);
    say(w, "after reading 4096 bytes, write of 5000 returned {d} (cut short: only one buffer was free)", .{partial});

    // 4. a short read: read(100) returns what is there, not what was asked
    const r = try nonblockingPipe();
    _ = try sys.write(r[1], "0123456789");
    _ = try sys.write(r[1], "abcdefghijklmnopqrst");
    var rb: [100]u8 = undefined;
    const rn = try sys.read(r[0], &rb);
    say(w, "read(100) after writes of 10 and 20 bytes returned {d}", .{rn});

    // 5. EINTR: a signal interrupts a blocked read when the handler was installed without SA_RESTART
    var fds: [2]i32 = undefined;
    _ = try sys.check(linux.pipe2(&fds, .{ .CLOEXEC = true })); // blocking this time
    const act: linux.Sigaction = .{ .handler = .{ .handler = onAlarm }, .mask = linux.sigemptyset(), .flags = 0 };
    _ = linux.sigaction(.ALRM, &act, null);
    const tv: Itimerval = .{ .interval_sec = 0, .interval_usec = 0, .value_sec = 0, .value_usec = 20_000 };
    _ = linux.syscall3(.setitimer, 0, @intFromPtr(&tv), 0);
    var eb: [8]u8 = undefined;
    if (sys.read(fds[0], &eb)) |_| say(w, "blocking read: returned data?", .{}) else |e| say(w, "blocking read on an empty pipe, a timer fires after 20 ms: error.{s}, handler ran: {}", .{ @errorName(e), got_signal });

    // 6. the loop that makes it right: sys.writeAll plus poll on EAGAIN, a reader thread on the other end
    const t = try nonblockingPipe();
    var total: usize = 0;
    var sum: u32 = 0;
    const th = try std.Thread.spawn(.{}, reader, .{ t[0], &total, &sum });
    var prng = std.Random.DefaultPrng.init(42);
    prng.random().bytes(big);
    var off: usize = 0;
    var calls: usize = 0;
    while (off < big.len) {
        const n = sys.write(t[1], big[off..]) catch |e| switch (e) {
            error.WouldBlock => {
                var pw = [_]linux.pollfd{.{ .fd = t[1], .events = linux.POLL.OUT, .revents = 0 }};
                _ = linux.poll(&pw, 1, -1);
                continue;
            },
            else => return e,
        };
        off += n;
        calls += 1;
    }
    sys.close(t[1]);
    th.join();
    say(w, "streamed {d} bytes through a pipe that holds {d}: the reader got {d}, checksums equal: {}, needed more than one write: {}", .{ off, cap, total, sum == std.hash.Crc32.hash(big), calls > 1 });
    try w.flush();
}
