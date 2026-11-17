const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
/// Writes to address 0 (assembly, so that the compiler cannot treat it as undefined behaviour and remove it): a segmentation fault.
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    g.print("about to crash\n");
    asm volatile ("movq $1, 0"
        :
        :
        : .{ .memory = true });
    g.print("not reached\n");
}
