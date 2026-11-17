//! loadhost PATH: load a library by name at run time (dlopen), find a symbol (dlsym), call it, unload it (dlclose).
//! The same work the dynamic loader does at start-up, requested by the program itself, with the same constructors and destructors.
const std = @import("std");

const Config = extern struct { verbosity: u32, flags: u32 };
const GreetFn = *const fn (*const Config, [*]u8, usize, [*:0]const u8) callconv(.c) usize;

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &obuf);
    const w = &fw.interface;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len != 2) {
        try w.writeAll("usage: loadhost LIBRARY\n");
        try w.flush();
        std.process.exit(64);
    }
    try w.writeAll("before dlopen\n");
    try w.flush();
    var lib = std.DynLib.open(args[1]) catch {
        try w.print("dlopen failed: {s}\n", .{std.mem.span(std.c.dlerror() orelse "?")});
        try w.flush();
        std.process.exit(1);
    };
    try w.writeAll("after dlopen\n");
    try w.flush();
    const g = lib.lookup(GreetFn, "greet") orelse {
        try w.writeAll("no symbol greet\n");
        try w.flush();
        std.process.exit(1);
    };
    var buf: [128]u8 = undefined;
    const cfg: Config = .{ .verbosity = 2, .flags = 0xf };
    const n = g(&cfg, &buf, buf.len, "dlopen");
    try w.print("{s}\n", .{buf[0..n]});
    try w.writeAll("before dlclose\n");
    try w.flush();
    lib.close();
    try w.writeAll("after dlclose\n");
    try w.flush();
}
