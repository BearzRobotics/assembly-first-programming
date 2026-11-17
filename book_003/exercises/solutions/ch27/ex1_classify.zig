//! Exercise 1: decide, for every member of sys.Error, what a caller should do. The switch has no `else` on purpose.
const std = @import("std");
const lib = @import("lib");
const sys = lib.sys;

const Action = enum { retry_now, retry_later, give_up, bug };

fn classify(e: sys.Error) Action {
    return switch (e) {
        error.Interrupted => .retry_now,
        error.WouldBlock, error.NoSpace => .retry_later,
        error.AccessDenied, error.NotFound, error.Exists, error.BrokenPipe, error.TooManyOpenFiles, error.IoError, error.Unexpected => .give_up,
        error.BadDescriptor, error.InvalidArgument => .bug,
    };
}

pub fn main(init: std.process.Init) !void {
    var buf: [2048]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    inline for (@typeInfo(sys.Error).error_set.error_names.?) |name| {
        try w.print("{s:<18} {s}\n", .{ name, @tagName(classify(@field(sys.Error, name))) });
    }
    try w.flush();
}
