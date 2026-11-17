//! crashy: reads text on standard input and expands escapes of the form `%N` (N a digit) from a four-entry table.
//! It has a bug: the table has four entries and the digit is not checked. The chapter finds the shortest input that triggers it.
const std = @import("std");

const names = [4][]const u8{ "alpha", "beta", "gamma", "delta" };

noinline fn expand(digit: u8) []const u8 {
    return names[digit - '0'];
}

pub fn main(init: std.process.Init) !void {
    var buf: [4096]u8 = undefined;
    var rd = std.Io.File.stdin().reader(init.io, &buf);
    var out_buf: [256]u8 = undefined;
    var out = std.Io.File.stdout().writer(init.io, &out_buf);
    var prev: u8 = 0;
    var n: usize = 0;
    while (true) {
        const piece = rd.interface.peekGreedy(1) catch break;
        for (piece) |b| {
            if (prev == '%' and b >= '0' and b <= '9') {
                try out.interface.print("[{s}]", .{expand(b)});
            } else if (b != '%') try out.interface.writeByte(b);
            prev = b;
            n += 1;
        }
        rd.interface.toss(piece.len);
    }
    try out.interface.print("\n{d} bytes\n", .{n});
    try out.interface.flush();
}
