//! rt_panic NAME: every way a Zig program can break a rule ends in the runtime's panic handler (section 24.5).
const rt = @import("rt");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = false }).entry),
    );
}

var sink: u8 = 0; // keeps the optimizer from deleting the code under test

fn bye() void {
    rt.print("exit handler ran\n", .{});
}

fn main(p: *const rt.Process) u8 {
    _ = rt.atexit(&bye);
    rt.print("starting\n", .{});
    const what = p.arg(1) orelse "ok";
    const eql = @import("std").mem.eql;
    const table = [_]u8{ 1, 2, 3 };
    const idx: usize = 3 + @as(usize, p.argc) - 2; // 3 when there is one argument after the name: out of range for a table of 3
    if (eql(u8, what, "explicit")) @panic("the program gave up");
    if (eql(u8, what, "index")) sink = table[idx];
    if (eql(u8, what, "overflow")) {
        var x: u8 = 250;
        x += @as(u8, @intCast(p.argc)) * 10; // 260 does not fit in a u8
        sink = x;
    }
    if (eql(u8, what, "unreachable")) unreachable;
    if (eql(u8, what, "exit")) rt.exit(42);
    return 0;
}
