//! ex5-green.zig - exercise 5: green threads that need different numbers of steps.  A finished thread drops out of the rotation.
const rt = @import("rt");
const green = @import("green");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = false }).entry),
    );
}

fn worker(steps: usize) void {
    var k: usize = 1;
    while (k <= steps) : (k += 1) {
        rt.print("T{d} {d}/{d}\n", .{ green.currentId(), k, steps });
        green.yield();
    }
}

fn main(_: *const rt.Process) u8 {
    green.init();
    _ = green.spawn(&worker, 1) catch return 1;
    _ = green.spawn(&worker, 3) catch return 1;
    _ = green.spawn(&worker, 2) catch return 1;
    green.joinAll();
    return 0;
}
