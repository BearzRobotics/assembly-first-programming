const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
/// Calls getpid (system call 39), which the strict policy does not allow.
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    g.print("about to call getpid\n");
    const pid = g.linux.syscall0(.getpid);
    g.print(if (pid > 0) "getpid worked\n" else "getpid failed\n");
}
