//! min_rt: one line of output on our own runtime (src/rt.zig).
const rt = @import("rt");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = false }).entry),
    );
}

fn main(_: *const rt.Process) u8 {
    rt.print("hello\n", .{});
    return 0;
}
