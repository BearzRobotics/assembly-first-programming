//! errdemo: error sets, defer and errdefer, and what a failing allocator shows (sections 27.1 and 27.2).
const std = @import("std");
const lib = @import("lib");
const sys = lib.sys;
const Writer = std.Io.Writer;

fn say(w: *Writer, comptime fmt: []const u8, args: anytype) void {
    w.print(fmt ++ "\n", args) catch {};
}

// ---- 1. an error set is a type, and a switch over it is checked by the compiler
/// No `else` branch: if `sys.Error` gains a member this function stops compiling, and that is the point.
fn describe(e: sys.Error) []const u8 {
    return switch (e) {
        error.AccessDenied => "permission problem (do not retry)",
        error.NotFound => "no such file (do not retry)",
        error.Exists => "already there",
        error.NoSpace => "the disk is full (retry later, or give up)",
        error.IoError => "the hardware reported a failure",
        error.Interrupted => "a signal arrived (retry at once)",
        error.WouldBlock => "not ready (wait, then retry)",
        error.BrokenPipe => "the reader is gone",
        error.BadDescriptor => "a bug in this program",
        error.InvalidArgument => "a bug in this program",
        error.TooManyOpenFiles => "descriptor limit reached",
        error.Unexpected => "an errno this program does not know",
    };
}

// ---- 2. defer runs on every path; errdefer only when the function returns an error. Both run last-in first-out.
fn step(w: *Writer, name: []const u8, fail_at: u8, n: u8) !void {
    say(w, "  do {s}", .{name});
    if (fail_at == n) return error.StepFailed;
}

fn pipeline(w: *Writer, fail_at: u8) !void {
    defer say(w, "  (defer) leaving pipeline", .{});
    try step(w, "A", fail_at, 1);
    errdefer say(w, "  (errdefer) undo A", .{});
    try step(w, "B", fail_at, 2);
    errdefer say(w, "  (errdefer) undo B", .{}); // 0.17.1 has no `errdefer |err|` form: the error is not available here
    try step(w, "C", fail_at, 3);
    errdefer say(w, "  (errdefer) undo C", .{});
    say(w, "  all steps done", .{});
}

// ---- 3. partial construction: three allocations, any of which may fail
const Widget = struct {
    a: []u8,
    b: []u8,
    c: []u8,

    fn init(alloc: std.mem.Allocator) !Widget {
        const a = try alloc.alloc(u8, 16);
        errdefer alloc.free(a);
        const b = try alloc.alloc(u8, 32);
        errdefer alloc.free(b);
        const c = try alloc.alloc(u8, 64);
        return .{ .a = a, .b = b, .c = c };
    }

    fn deinit(self: Widget, alloc: std.mem.Allocator) void {
        alloc.free(self.a);
        alloc.free(self.b);
        alloc.free(self.c);
    }
};

pub fn main(init: std.process.Init) !void {
    var buf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;

    const names = @typeInfo(sys.Error).error_set.error_names.?;
    say(w, "sys.Error has {d} members; first: {s}, last: {s}", .{ names.len, names[0], names[names.len - 1] });
    say(w, "describe(error.Interrupted) = {s}", .{describe(error.Interrupted)});
    say(w, "describe(error.NoSpace)     = {s}", .{describe(error.NoSpace)});
    say(w, "@errorName(error.StepFailed) = {s}", .{@errorName(error.StepFailed)});

    for ([_]u8{ 0, 3, 2, 1 }) |fail_at| {
        say(w, "pipeline, failing at step {d}:", .{fail_at});
        pipeline(w, fail_at) catch |e| say(w, "  returned error.{s}", .{@errorName(e)});
    }

    for (0..4) |fail_index| {
        var fa = std.testing.FailingAllocator.init(init.gpa, .{ .fail_index = fail_index });
        const alloc = fa.allocator();
        if (Widget.init(alloc)) |wd| {
            wd.deinit(alloc);
            say(w, "Widget.init, allocation {d} fails: succeeded (only 3 allocations are made)", .{fail_index});
        } else |e| {
            say(w, "Widget.init, allocation {d} fails: error.{s}; allocated {d} bytes, freed {d} bytes", .{ fail_index, @errorName(e), fa.allocated_bytes, fa.freed_bytes });
        }
    }
    try w.flush();
}
