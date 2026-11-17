const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
/// Prints argc and each argument; exits with argc (so the loader's own exit status carries a number back).
pub fn guest_main(argc: usize, argv: [*]const [*:0]const u8) void {
    var buf: [24]u8 = undefined;
    g.print("argc=");
    g.print(g.dec(&buf, argc));
    g.print("\n");
    for (0..argc) |i| {
        g.print("argv[");
        g.print(g.dec(&buf, i));
        g.print("]=");
        g.print(g.cstr(argv[i]));
        g.print("\n");
    }
    g.exit(@intCast(argc));
}
