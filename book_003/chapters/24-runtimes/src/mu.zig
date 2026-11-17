//! mu: run a mu program (src/vm.zig) on Zig's standard runtime: `mu [--gc-threshold N] [--keep-dead] [--bug NAME] [--stats] FILE`.
const std = @import("std");
const vm = @import("vm");

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const gpa = init.gpa;
    var opts: vm.Options = .{};
    var stats = false;
    var path: ?[:0]const u8 = null;
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| {
        if (std.mem.eql(u8, a, "--stats")) {
            stats = true;
        } else if (std.mem.eql(u8, a, "--keep-dead")) {
            opts.keep_dead = true;
        } else if (std.mem.eql(u8, a, "--gc-threshold")) {
            opts.min_threshold = try std.fmt.parseInt(usize, it.next() orelse return 2, 10);
        } else if (std.mem.eql(u8, a, "--bug")) {
            opts.bug = std.meta.stringToEnum(vm.Bug, it.next() orelse return 2) orelse return 2;
        } else path = a;
    }
    var buf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    defer w.interface.flush() catch {};
    const text = std.Io.Dir.cwd().readFileAlloc(io, path orelse return 2, gpa, .limited(1 << 20)) catch |e| {
        try w.interface.print("cannot read the program: {s}\n", .{@errorName(e)});
        return 1;
    };
    defer gpa.free(text);
    const prog = vm.parse(gpa, text) catch |e| {
        try w.interface.print("syntax error: {s}\n", .{@errorName(e)});
        return 1;
    };
    defer gpa.free(prog);
    var m = vm.Vm.init(gpa, opts);
    defer m.deinit();
    const result = m.run(prog);
    try w.interface.writeAll(m.out.items);
    if (stats) try w.interface.print("collections {d}, allocated {d}, freed {d}, peak live {d}\n", .{ m.stats.collections, m.stats.allocated, m.stats.freed, m.stats.peak_live });
    result catch |e| {
        try w.interface.print("error: {s}\n", .{@errorName(e)});
        return 1;
    };
    return 0;
}
