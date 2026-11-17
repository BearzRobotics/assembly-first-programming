const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
/// Writes to file descriptor 5: write is allowed by the strict policy, but only for descriptors 1 and 2.
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    g.print("writing to fd 5\n");
    const r = g.linux.syscall3(.write, 5, @intFromPtr("x"), 1);
    g.print(if (@as(isize, @bitCast(r)) < 0) "write to fd 5 failed\n" else "write to fd 5 worked\n");
}
