const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    g.print("hello from the guest\n");
}
