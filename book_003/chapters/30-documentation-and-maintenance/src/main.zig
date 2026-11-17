//! The `tally` command line tool: print line, word and byte counts of files or standard input.
const std = @import("std");
const tally = @import("tally");

const usage =
    \\usage: tally [-l] [-w] [-c] [--config FILE] [FILE...]
    \\       tally --version | --help
    \\
    \\Print the number of lines, words and bytes of each FILE (standard input when there is none).
    \\  -l, -w, -c      print only the lines, words or bytes
    \\  --config FILE   read FILE (see tally.conf(5)); the options above override its `mode`
    \\  --version       print the version and exit
    \\  --help          print this text and exit
    \\
;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var out_buf: [512]u8 = undefined;
    var out = std.Io.File.stdout().writer(io, &out_buf);
    const w = &out.interface;
    var err_buf: [256]u8 = undefined;
    var errw = std.Io.File.stderr().writer(io, &err_buf);
    const e = &errw.interface;

    var cfg: tally.Config = .{};
    var mode: ?tally.Mode = null;
    var files: std.ArrayList([]const u8) = .empty;
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator()); // portable: Iterator.init is a compile error on Windows
    _ = it.next();
    while (it.next()) |arg| {
        if (std.mem.eql(u8, arg, "--help")) {
            try w.writeAll(usage);
            try w.flush();
            return;
        } else if (std.mem.eql(u8, arg, "--version")) {
            try w.print("tally {s}\n", .{tally.version});
            try w.flush();
            return;
        } else if (std.mem.eql(u8, arg, "-l")) {
            mode = .lines;
        } else if (std.mem.eql(u8, arg, "-w")) {
            mode = .words;
        } else if (std.mem.eql(u8, arg, "-c")) {
            mode = .bytes;
        } else if (std.mem.eql(u8, arg, "--config")) {
            const path = it.next() orelse {
                try e.writeAll("tally: --config needs a file name\n");
                try e.flush();
                std.process.exit(2);
            };
            const text = std.Io.Dir.cwd().readFileAlloc(io, path, init.arena.allocator(), .limited(1 << 16)) catch |err| {
                try e.print("tally: cannot read {s}: {s}\n", .{ path, @errorName(err) });
                try e.flush();
                std.process.exit(2);
            };
            var at: usize = 0;
            cfg = tally.parseConfig(text, &at) catch |err| {
                try e.print("tally: {s}:{d}: {s}\n", .{ path, at, @errorName(err) });
                try e.flush();
                std.process.exit(2);
            };
        } else if (arg.len > 1 and arg[0] == '-') {
            try e.print("tally: unknown option {s}\n", .{arg});
            try e.flush();
            std.process.exit(2);
        } else try files.append(init.arena.allocator(), arg);
    }
    const shown = mode orelse cfg.mode;

    var total: tally.Counts = .{};
    if (files.items.len == 0) {
        var buf: [4096]u8 = undefined;
        var ctr: tally.Counter = .{};
        var rd = std.Io.File.stdin().reader(io, &buf);
        while (true) {
            const piece = rd.interface.peekGreedy(1) catch break;
            ctr.feed(piece);
            rd.interface.toss(piece.len);
        }
        try show(w, ctr.finish(), shown, null);
    } else for (files.items) |path| {
        const data = std.Io.Dir.cwd().readFileAlloc(io, path, init.arena.allocator(), .limited(1 << 28)) catch |err| {
            try e.print("tally: {s}: {s}\n", .{ path, @errorName(err) });
            try e.flush();
            std.process.exit(1);
        };
        const c = tally.count(data);
        if (cfg.max_line_warn != 0 and c.max_line > cfg.max_line_warn)
            try e.print("tally: {s}: a line has {d} bytes (limit {d})\n", .{ path, c.max_line, cfg.max_line_warn });
        try show(w, c, shown, path);
        tally.add(&total, c);
    }
    if (files.items.len > 1) try show(w, total, shown, "total");
    try w.flush();
    try e.flush();
}

fn show(w: *std.Io.Writer, c: tally.Counts, mode: tally.Mode, name: ?[]const u8) !void {
    switch (mode) {
        .all => try w.print("{d:>8}{d:>8}{d:>8}", .{ c.lines, c.words, c.bytes }),
        .lines => try w.print("{d:>8}", .{c.lines}),
        .words => try w.print("{d:>8}", .{c.words}),
        .bytes => try w.print("{d:>8}", .{c.bytes}),
    }
    if (name) |n| try w.print(" {s}", .{n});
    try w.writeAll("\n");
}
