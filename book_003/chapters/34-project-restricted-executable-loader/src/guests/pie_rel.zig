const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
// A table of pointers in writable data: in a position-independent executable every one of these 8-byte words is
// base + (a constant the linker computed), which only the loader can fill in: one R_X86_64_RELATIVE relocation each.
const words = [_][]const u8{ "alpha\n", "beta\n", "gamma\n" };
var table: [3]*const [6]u8 = undefined;
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    g.print("relocated: ");
    inline for (0..3) |i| {
        _ = i;
    }
    for (words) |w| g.print(w);
    // a pointer stored in .data and called through: needs relocation too
    g.print(if (@intFromPtr(&words) != 0) "pointer table ok\n" else "pointer table BAD\n");
    _ = &table;
}
