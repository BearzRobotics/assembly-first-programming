const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
// A constant table of pointers: in a position-independent program the linker puts it in a segment that must be writable while
// the relocations are applied and should be read-only afterwards (PT_GNU_RELRO: "read-only after relocation").
const words = [_][]const u8{ "alpha\n", "beta\n" };
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    // a write into that table; in assembly, so that the compiler (which knows the table is constant) cannot reason it away
    asm volatile ("movq $0, (%[a])"
        :
        : [a] "r" (@intFromPtr(&words)),
        : .{ .memory = true });
    g.print("wrote into data that RELRO should have made read-only\n");
}
