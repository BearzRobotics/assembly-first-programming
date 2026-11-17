const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
/// A thread-local variable: the linker records it in a PT_TLS segment, which needs a thread pointer that a minimal loader does not set up.
threadlocal var per_thread: u32 = 5;
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    per_thread += 1;
    g.print("tls worked\n");
}
