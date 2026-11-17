//! Exercise 3: does reading an untouched anonymous page cost a page fault? And does writing to it afterwards cost another?
const std = @import("std");
const lib = @import("lib");
const vm = lib.vm;
const sys = lib.sys;

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};
    const ps = sys.pageSize();
    const n = 64;
    const m = try sys.mmap(n * ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    defer sys.munmap(m);
    const p: [*]volatile u8 = @ptrCast(m.ptr);
    const f0 = vm.faults();
    var sum: usize = 0;
    for (0..n) |i| sum += p[i * ps]; // read every page
    const f1 = vm.faults();
    for (0..n) |i| p[i * ps] = 1; // write every page
    const f2 = vm.faults();
    try out.print("reading {d} untouched pages: faults {d}, pages in memory after: {d}\n", .{ n, f1.minor - f0.minor, try vm.residentPages(@intFromPtr(m.ptr), m.len) });
    try out.print("then writing them: faults {d}\n", .{f2.minor - f1.minor});
}
