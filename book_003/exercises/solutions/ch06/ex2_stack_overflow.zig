//! Exercise 2: run out of stack on purpose and survive to say so. The handler cannot run on the stack that just overflowed,
//! so it needs an alternate signal stack (sigaltstack) and SA_ONSTACK.
const std = @import("std");
const linux = std.os.linux;

var alt: [32 * 1024]u8 align(16) = undefined;
var depth: usize = 0;
var handler_sp: usize = 0;

fn onSegv(_: linux.SIG, _: *const linux.siginfo_t, _: ?*anyopaque) callconv(.c) void {
    var here: u8 = 0;
    handler_sp = @intFromPtr(&here);
    const on_alt = handler_sp >= @intFromPtr(&alt) and handler_sp < @intFromPtr(&alt) + alt.len;
    var buf: [128]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, "stack overflow caught: depth reached 1000: {}; the handler ran on the alternate stack: {}\n", .{ depth >= 1000, on_alt }) catch unreachable;
    _ = linux.write(1, s.ptr, s.len);
    linux.exit_group(0);
}

fn recurse(n: usize) usize {
    var frame: [256]u8 = undefined;
    frame[0] = @truncate(n);
    depth = n;
    std.mem.doNotOptimizeAway(&frame);
    return recurse(n + 1) +% frame[0];
}

pub fn main(init: std.process.Init) !void {
    _ = init;
    const ss: linux.stack_t = .{ .sp = &alt, .size = alt.len, .flags = 0 };
    _ = linux.syscall2(.sigaltstack, @intFromPtr(&ss), 0);
    const act: linux.Sigaction = .{ .handler = .{ .sigaction = onSegv }, .mask = linux.sigemptyset(), .flags = linux.SA.SIGINFO | linux.SA.ONSTACK };
    _ = linux.sigaction(.SEGV, &act, null);
    _ = recurse(0);
}
