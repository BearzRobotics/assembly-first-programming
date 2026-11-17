//! Exercise 1: two descriptors on one file, each with its own offset. The first writes "AAAA", the second writes "BB".
//! Without O_APPEND the second overwrites the start of the first's data ("BBAA"); with O_APPEND each write goes to the end ("AAAABB").
const std = @import("std");
const sys = @import("sys");

fn demo(out: *std.Io.Writer, path: [:0]const u8, append: bool) !void {
    const a = try sys.open(path, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .APPEND = append }, 0o600);
    defer sys.close(a);
    const b = try sys.open(path, .{ .ACCMODE = .WRONLY, .APPEND = append }, 0);
    defer sys.close(b);
    try sys.writeAll(a, "AAAA");
    try sys.writeAll(b, "BB");
    var buf: [16]u8 = undefined;
    const rd = try sys.open(path, .{ .ACCMODE = .RDONLY }, 0);
    defer sys.close(rd);
    const n = try sys.read(rd, &buf);
    try out.print("{s}: {s}\n", .{ if (append) "with O_APPEND   " else "without O_APPEND", buf[0..n] });
}

pub fn main(init: std.process.Init) !void {
    var buf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const path: [:0]const u8 = if (args.len > 1) args[1] else "ex1.tmp";
    try demo(out, path, false);
    try demo(out, path, true);
    try sys.unlink(path);
}
