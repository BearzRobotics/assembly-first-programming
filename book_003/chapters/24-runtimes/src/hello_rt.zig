//! hello_rt: a program that runs on our own runtime (src/rt.zig): no C library, no std start-up code.
const rt = @import("rt");
const std = @import("std");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = false }).entry),
    );
}

fn bye() void {
    rt.print("exit handler ran\n", .{});
}

fn main(p: *const rt.Process) u8 {
    rt.print("argc = {d}\n", .{p.argc});
    var i: usize = 0;
    while (p.arg(i)) |a| : (i += 1) rt.print("argv[{d}] = {s}\n", .{ i, a });
    rt.print("page size (AT_PAGESZ) = {d}\n", .{p.aux(std.elf.AT.PAGESZ).?});
    rt.print("secure mode (AT_SECURE) = {d}\n", .{p.aux(std.elf.AT.SECURE).?});
    rt.print("HOME is {s}\n", .{if (p.getenv("HOME") != null) "set" else "not set"});
    _ = rt.atexit(&bye);
    return if (p.argc > 1) 3 else 0;
}
