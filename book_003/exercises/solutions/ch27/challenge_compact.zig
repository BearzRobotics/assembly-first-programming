//! Challenge: compact a kvlog file (drop overwritten and deleted records) so that a crash at ANY point leaves a file
//! that recovers to the same data. Plan: write the live records to FILE.new, fsync it, rename it over FILE, fsync the
//! directory. COMPACT_STOP=mid-write|before-rename|after-rename simulates the power going at that point.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;
const RealFile = lib.realfile.RealFile;
const Store = lib.wal.Store(RealFile, true);

pub fn main(init: std.process.Init) !void {
    const alloc = init.gpa;
    var it = init.minimal.args.iterate();
    _ = it.next();
    const path = it.next().?;
    const stop = init.environ_map.get("COMPACT_STOP") orelse "";
    const new_path = try std.fmt.allocPrintSentinel(alloc, "{s}.new", .{path}, 0);
    defer alloc.free(new_path);

    var old_file = try RealFile.open(path);
    defer old_file.close();
    var old = try Store.open(alloc, &old_file, 1);
    defer old.deinit();

    sys.unlink(new_path) catch |e| if (e != error.NotFound) return e; // a leftover from an earlier crash
    var new_file = try RealFile.open(new_path);
    defer new_file.close();
    if (std.mem.eql(u8, stop, "mid-write")) new_file.crash_after = 20;
    var fresh = try Store.open(alloc, &new_file, 1 << 20); // one flush at the end: buffered until then
    defer fresh.deinit();
    const keys = try old.sortedKeys(alloc);
    defer alloc.free(keys);
    for (keys) |k| try fresh.put(k, old.get(k).?);
    try fresh.flush(); // writes the buffer and fsyncs the new file
    if (std.mem.eql(u8, stop, "before-rename")) linux.exit_group(99);
    try sys.rename(new_path, path);
    if (std.mem.eql(u8, stop, "after-rename")) linux.exit_group(99);
    const slash = std.mem.lastIndexOfScalar(u8, path, '/');
    const dir = try alloc.dupeSentinel(u8, if (slash) |s| path[0..s] else ".", 0);
    defer alloc.free(dir);
    const dfd = try sys.open(dir, .{ .ACCMODE = .RDONLY, .DIRECTORY = true, .CLOEXEC = true }, 0);
    defer sys.close(dfd);
    try sys.fsync(dfd);
}
