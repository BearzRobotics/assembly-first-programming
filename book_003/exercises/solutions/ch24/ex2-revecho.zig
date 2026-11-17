//! ex2-revecho.zig - exercise 2: print the arguments in reverse order, one per line, on our own runtime; exit with status argc.
const rt = @import("rt");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = false }).entry),
    );
}

fn main(p: *const rt.Process) u8 {
    var i = p.argc;
    while (i > 1) {
        i -= 1;
        rt.print("{s}\n", .{p.arg(i).?});
    }
    return @intCast(p.argc);
}
