//! ex4-exit.zig - exercise 4: three exit handlers.  They run last-registered first, AFTER main returns, and BEFORE the output buffer is flushed.
const rt = @import("rt");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = false }).entry),
    );
}

fn h1() void {
    rt.print("handler 1\n", .{});
}
fn h2() void {
    rt.print("handler 2\n", .{});
}
fn h3() void {
    rt.print("handler 3\n", .{});
}

fn main(_: *const rt.Process) u8 {
    _ = rt.atexit(&h1);
    _ = rt.atexit(&h2);
    _ = rt.atexit(&h3);
    rt.print("main is done\n", .{});
    return 0;
}
