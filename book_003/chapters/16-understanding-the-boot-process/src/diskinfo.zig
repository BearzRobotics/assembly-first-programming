//! diskinfo IMAGE: print what a firmware would find on a disk image: the boot signature, the MBR partition table and,
//! when the MBR is a "protective" one, the GPT header and its partitions.
const std = @import("std");
const parts = @import("parts.zig");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var args = init.minimal.args.iterate();
    _ = args.next();
    const path = args.next() orelse {
        std.debug.print("usage: diskinfo IMAGE\n", .{});
        std.process.exit(2);
    };

    var out_buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &out_buf);
    const out = &w.interface;

    const file = try std.Io.Dir.cwd().openFile(io, path, .{});
    defer file.close(io);
    var head: [parts.sector * 40]u8 = undefined; // sector 0, the GPT header, and the first 32 sectors of entries
    const n = try file.readPositionalAll(io, &head, 0);
    if (n < parts.sector) {
        try out.print("{s}: shorter than one sector\n", .{path});
        try out.flush();
        std.process.exit(1);
    }

    const m = parts.parseMbr(head[0..parts.sector]);
    try out.print("boot signature (55 AA at 510): {s}\n", .{if (m.signature_ok) "present" else "MISSING"});
    try out.print("MBR disk id: {x:0>8}\n", .{m.disk_id});
    var protective = false;
    for (m.parts) |maybe| {
        const p = maybe orelse continue;
        if (p.kind == 0xEE) protective = true;
        try out.print("MBR partition {d}: type {x:0>2}{s} first {d} sectors {d}\n", .{ p.index, p.kind, if (p.boot) " active" else "", p.first_lba, p.sectors });
    }

    if (protective and n >= parts.sector * 2) {
        const h = parts.parseGptHeader(head[parts.sector .. parts.sector * 2]) catch {
            try out.print("protective MBR but no GPT header at LBA 1\n", .{});
            try out.flush();
            return;
        };
        var g: [36]u8 = undefined;
        try out.print("GPT revision {x}, header {d} bytes, disk guid {s}\n", .{ h.revision, h.header_size, parts.fmtGuid(h.disk_guid, &g) });
        try out.print("GPT usable LBAs {d}..{d}, backup header at {d}, {d} entries of {d} bytes at LBA {d}\n", .{ h.first_usable, h.last_usable, h.backup_lba, h.entry_count, h.entry_size, h.entries_lba });
        const base = h.entries_lba * parts.sector;
        var i: usize = 0;
        while (i < h.entry_count and base + (i + 1) * h.entry_size <= n) : (i += 1) {
            const e = parts.parseGptEntry(head[base + i * h.entry_size ..][0..h.entry_size]) orelse continue;
            var t: [36]u8 = undefined;
            try out.print("GPT partition {d}: type {s} first {d} last {d} name \"{s}\"\n", .{ i + 1, parts.fmtGuid(e.type_guid, &t), e.first_lba, e.last_lba, e.name[0..e.name_len] });
        }
    }
    try out.flush();
}
