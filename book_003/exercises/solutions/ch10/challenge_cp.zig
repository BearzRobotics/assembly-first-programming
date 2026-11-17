//! Challenge: `cp IMAGE SRC DST` copies a file INSIDE a TFS1 image (the library has get and put; the tool has no cp).
//! The copy must be a different inode with the same bytes, fsck must stay clean, and a refused copy (the destination directory
//! missing, or no space) must leave the image unchanged: the library already checks space before it changes anything.
const std = @import("std");
const sys = @import("sys");
const tfs = @import("tfs");

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 4) return 2;
    const fd = try sys.open(args[1], .{ .ACCMODE = .RDWR }, 0);
    defer sys.close(fd);
    var img = try tfs.Image.open(fd);
    const data = img.get(arena, args[2]) catch |e| {
        std.debug.print("cp: {s}: {s}\n", .{ args[2], @errorName(e) });
        return 1;
    };
    img.put(arena, args[3], data, 1700000100) catch |e| {
        std.debug.print("cp: {s}: {s}\n", .{ args[3], @errorName(e) });
        return 1;
    };
    return 0;
}
