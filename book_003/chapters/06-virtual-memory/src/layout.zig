//! layout: where does each part of a running program live? Prints one address from each kind of memory and the mapping it is in.
//!   layout            the table
//!   layout --stack    only the address of a local variable (to compare runs: address-space randomization)
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const vm = lib.vm;
const sys = lib.sys;

const table = [_]u32{ 11, 22, 33, 44 }; // a constant table: read-only data (.rodata)
var initialized: u64 = 0x1234; // .data
var zeroed: [64]u8 = @splat(0); // .bss: zero-initialised by the kernel, takes no space in the file

fn codeAddress() void {}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    var local: u32 = 7; // the stack
    var it = init.minimal.args.iterate();
    _ = it.next();
    if (it.next()) |a| if (std.mem.eql(u8, a, "--stack")) {
        try out.print("{x}\n", .{@intFromPtr(&local)});
        return;
    };

    // the heap (brk): the kernel keeps one "program break"; moving it up by a page makes the [heap] mapping exist
    const brk0 = linux.brk(0);
    const brk1 = linux.brk(brk0 + sys.pageSize());
    // an anonymous mapping: what malloc and Zig's page_allocator use for big blocks
    const m = try sys.mmap(sys.pageSize(), .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    defer sys.munmap(m);

    var maps_buf: [256 * 1024]u8 = undefined;
    const maps = try vm.readMaps("self", &maps_buf);

    const Item = struct { name: []const u8, addr: usize };
    const items = [_]Item{
        .{ .name = "code", .addr = @intFromPtr(&codeAddress) },
        .{ .name = "rodata", .addr = @intFromPtr(&table) },
        .{ .name = "data", .addr = @intFromPtr(&initialized) },
        .{ .name = "bss", .addr = @intFromPtr(&zeroed) },
        .{ .name = "brk heap", .addr = brk1 - 16 },
        .{ .name = "mmap", .addr = @intFromPtr(m.ptr) },
        .{ .name = "stack", .addr = @intFromPtr(&local) },
    };
    var image_max: usize = 0; // the highest address among code, rodata, data and bss
    var heap: usize = 0;
    var map: usize = 0;
    var stack: usize = 0;
    try out.print("{s:<9} {s:<6} {s:<5} {s}\n", .{ "WHAT", "KIND", "PERM", "MAPPING NAME" });
    for (items) |item| {
        const r = vm.findRegion(maps, item.addr) orelse {
            try out.print("{s:<9} not mapped?\n", .{item.name});
            continue;
        };
        const base = std.fs.path.basename(r.name);
        try out.print("{s:<9} {s:<6} {s:<5} {s}\n", .{ item.name, @tagName(vm.kindOf(r)), &r.perms, base });
        if (std.mem.eql(u8, item.name, "brk heap")) heap = item.addr else if (std.mem.eql(u8, item.name, "mmap")) map = item.addr else if (std.mem.eql(u8, item.name, "stack")) stack = item.addr else image_max = @max(image_max, item.addr);
    }
    try out.print("program image < heap < mmap < stack: {}\n", .{image_max < heap and heap < map and map < stack});
}
