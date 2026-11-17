// Resource cost: the same 1000 bytes written one system call at a time, or through a buffer.
// usage: bytes unbuffered | bytes buffered      (writes 1000 'x' to standard output)
const std = @import("std");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const mode = it.next() orelse return error.Usage;
    if (std.mem.eql(u8, mode, "unbuffered")) {
        for (0..1000) |_| _ = linux.write(1, "x", 1); // 1000 system calls
    } else if (std.mem.eql(u8, mode, "buffered")) {
        var buf: [1000]u8 = undefined;
        var w = std.Io.File.stdout().writer(init.io, &buf);
        for (0..1000) |_| try w.interface.writeByte('x'); // fills the buffer ...
        try w.interface.flush(); // ... one system call
    } else return error.Usage;
}
