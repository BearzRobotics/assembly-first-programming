//! Independent challenge: reserve a gigabyte of address space, commit it only as the arena grows.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const vm = lib.vm;
const sys = lib.sys;

const Arena = struct {
    base: []align(4096) u8, // the whole reservation: PROT_NONE until committed
    committed: usize = 0,
    used: usize = 0,
    const step = 1 << 20; // commit 1 MiB at a time

    fn init(reserve: usize) !Arena {
        // PROT_NONE + NORESERVE: address space only, no memory is promised
        return .{ .base = try sys.mmap(reserve, .{}, .{ .TYPE = .PRIVATE, .ANONYMOUS = true, .NORESERVE = true }, -1, 0) };
    }
    fn deinit(a: *Arena) void {
        sys.munmap(a.base);
    }
    fn alloc(a: *Arena, n: usize) ![]u8 {
        const end = a.used + n;
        if (end > a.base.len) return error.OutOfAddressSpace;
        while (end > a.committed) { // make [committed, committed + step) readable and writable
            try sys.mprotect(@alignCast(a.base[a.committed .. a.committed + step]), .{ .READ = true, .WRITE = true });
            a.committed += step;
        }
        const r = a.base[a.used..end];
        a.used = end;
        return r;
    }
};

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};
    var a = try Arena.init(1 << 30);
    defer a.deinit();
    try out.print("reserved {d} bytes; committed {d}; pages in memory {d}\n", .{ a.base.len, a.committed, try vm.residentPages(@intFromPtr(a.base.ptr), 8 << 20) });
    for (0..5) |_| {
        const block = try a.alloc(1 << 20);
        @memset(block, 0xAB); // touching it is what brings the pages in
    }
    try out.print("after 5 MiB allocated and written: committed {d}; pages in memory {d} (5 MiB is {d} pages)\n", .{ a.committed, try vm.residentPages(@intFromPtr(a.base.ptr), 8 << 20), (5 << 20) / sys.pageSize() });
    try out.print("a 2 GiB request fails: {}\n", .{if (a.alloc(2 << 30)) |_| false else |e| e == error.OutOfAddressSpace});
}
