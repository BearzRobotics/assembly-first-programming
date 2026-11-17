//! Exercise 4: what does a fork cost when the parent has 64 MiB of touched memory? Not a copy: page faults only for pages written.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const vm = lib.vm;
const sys = lib.sys;

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};
    const ps = sys.pageSize();
    const pages = 16384; // 64 MiB
    const m = try sys.mmap(pages * ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    defer sys.munmap(m);
    for (0..pages) |i| m[i * ps] = 1;
    try out.print("parent touched {d} pages; pages in memory: {d}\n", .{ pages, try vm.residentPages(@intFromPtr(m.ptr), m.len) });
    try out.flush();

    const touched = pages / 10;
    const pid: i32 = @intCast(linux.fork());
    if (pid == 0) {
        for (0..touched) |i| m[i * ps] = 2; // the child writes to a tenth of the pages
        linux.exit_group(0);
    }
    var st: i32 = 0;
    var ru: linux.rusage = undefined;
    _ = linux.wait4(pid, &st, 0, &ru);
    const f: usize = @intCast(ru.minflt);
    try out.print("the child wrote to {d} pages and took at least that many faults: {}\n", .{ touched, f >= touched });
    try out.print("but far fewer than one per page of the parent: {}\n", .{f < pages / 2});
    try out.print("the parent's own pages are untouched by the child's writes: {}\n", .{m[0] == 1 and m[touched * ps] == 1});
}
