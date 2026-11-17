const g = @import("g.zig");
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (g.start_asm
        :
        : [entry] "X" (&g.entry),
    );
}
var counter: u64 = 0x1122334455667788; // .data: must arrive with this value
var zeros: [20000]u8 = undefined; // .bss, larger than a page: must arrive zeroed (uninitialised memory is the loader's job)
pub fn guest_main(_: usize, _: [*]const [*:0]const u8) void {
    var bad: usize = 0;
    for (&zeros) |*b| {
        if (b.* != 0) bad += 1;
    }
    zeros[19999] = 1; // and writable
    if (counter != 0x1122334455667788) bad += 1000000;
    if (bad == 0) {
        g.print("data and bss ok\n");
    } else {
        g.print("data or bss WRONG\n");
        g.exit(1);
    }
}
