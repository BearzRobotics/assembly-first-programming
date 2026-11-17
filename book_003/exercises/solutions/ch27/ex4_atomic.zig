//! Exercise 4: replace a file so that a crash leaves either the old or the new contents, never a mixture.
//! The four steps: write a temporary file, fsync it, rename it over the target, fsync the directory.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;

fn replace(dir: [:0]const u8, tmp: [:0]const u8, target: [:0]const u8, bytes: []const u8) !void {
    const fd = try sys.open(tmp, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o644);
    defer sys.close(fd);
    try sys.writeAll(fd, bytes);
    try sys.fsync(fd); // 1. the data is on the medium before the name points at it
    try sys.rename(tmp, target); // 2. the switch: atomic
    const dfd = try sys.open(dir, .{ .ACCMODE = .RDONLY, .DIRECTORY = true, .CLOEXEC = true }, 0);
    defer sys.close(dfd);
    try sys.fsync(dfd); // 3. the rename itself is durable
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const dir = it.next().?;
    const target = it.next().?;
    const tmp = it.next().?;
    const text = it.next().?;
    try replace(dir, tmp, target, text);
}
