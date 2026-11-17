//! Challenge: list the partitions of a GPT image even when the PRIMARY header or entry array is damaged, by using the backup at the end
//! of the disk (that is what the backup is for). Prints which copy was used.
const std = @import("std");
const sys = @import("sys");
const blk = @import("blk");
const part = @import("part");

fn tryCopy(arena: std.mem.Allocator, dev: *blk.Dev, header_lba: u64) !?[]part.Part {
    var s: [512]u8 = undefined;
    try dev.read(header_lba, &s);
    const h = part.parseGptHeader(&s) orelse return null;
    if (!h.header_crc_ok or h.entry_size != part.gpt_entry_size or h.num_entries > 1024) return null;
    const array = try arena.alloc(u8, h.num_entries * h.entry_size);
    try dev.read(h.entries_lba, array);
    if (std.hash.Crc32.hash(array) != h.entries_crc) return null; // this copy's array does not match its own checksum
    var list: std.ArrayList(part.Part) = .empty;
    for (0..h.num_entries) |slot| if (part.getGptEntry(array, slot)) |p| try list.append(arena, p);
    return try list.toOwnedSlice(arena);
}

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    var buf: [1024]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const args = try init.minimal.args.toSlice(arena);
    var dev = try blk.Dev.open(args[1], false);
    defer dev.close();
    var used: []const u8 = "primary";
    const parts = (try tryCopy(arena, &dev, 1)) orelse blk: {
        used = "backup";
        break :blk (try tryCopy(arena, &dev, dev.sectors - 1)) orelse {
            try out.print("both copies are damaged\n", .{});
            return 1;
        };
    };
    try out.print("using the {s} copy: {d} partitions\n", .{ used, parts.len });
    for (parts) |p| try out.print("{d} {d} {d}\n", .{ p.index, p.first, p.sectors });
    return 0;
}
