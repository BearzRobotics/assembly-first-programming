//! Exercise 3: print the memory map only when the command line contains the flag `verbose`; always print the summary.
//! Build:  zig build -Dkernel=../../exercises/solutions/ch17/ex3_kernel.zig --prefix out/ex3     (from the chapter directory)
const std = @import("std");
const bootinfo = @import("bootinfo");
const serial = @import("serial");
const cmdline = @import("cmdline");

pub const panic = std.debug.FullPanic(fail);

fn fail(msg: []const u8, _: ?usize) noreturn {
    serial.print("kernel: panic: {s}\n", .{msg});
    serial.qemuExit(0x7F);
}

export fn kmain(info: *const bootinfo.BootInfo) callconv(.c) noreturn {
    serial.init();
    if (info.magic != bootinfo.magic) serial.qemuExit(0x7D);
    const verbose = cmdline.get(info.commandLine(), "verbose") != null;
    var usable: u64 = 0;
    for (info.entries()) |e| {
        if (verbose) serial.print("kernel:   {x:0>8} +{x:0>8} kind {d}\n", .{ e.base, e.length, e.kind });
        if (e.kind == bootinfo.MemEntry.usable) usable += e.length;
    }
    serial.print("kernel: {d} entries, {d} KiB usable (verbose={})\n", .{ info.mmap_count, usable / 1024, verbose });
    serial.qemuExit(0x10);
}
