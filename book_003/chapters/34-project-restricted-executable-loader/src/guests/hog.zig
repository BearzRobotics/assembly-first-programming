const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
/// Asks the kernel for more and more memory with brk, one MiB at a time (it never touches the pages), up to 512 MiB.
/// With an address-space limit the kernel refuses at some point; without one it does not.
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    const cur = g.linux.syscall1(.brk, 0);
    var mib: usize = 0;
    while (mib < 512) : (mib += 1) {
        const want = cur + (mib + 1) * 1024 * 1024;
        const got = g.linux.syscall1(.brk, want);
        if (got != want) {
            g.print("brk refused\n");
            g.exit(9);
        }
    }
    g.print("brk never refused\n");
}
