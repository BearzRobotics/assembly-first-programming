const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
/// Never ends by itself: the CPU-time limit must stop it.
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    var x: u64 = 0;
    while (true) {
        x +%= 1;
        asm volatile ("" : : [x] "r" (x));
    }
}
