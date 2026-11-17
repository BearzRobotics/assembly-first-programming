//! A UEFI application in Zig: the firmware has already set up long mode, paging, a console and a memory map; the
//! program is an ordinary PE32+ file and its `main` is called by the firmware with a pointer to the System Table
//! (std.os.uefi stores it in `uefi.system_table`). Compare with the BIOS path: nothing here switches modes.
const std = @import("std");
const uefi = std.os.uefi;

fn print(comptime fmt: []const u8, args: anytype) void {
    var narrow: [512]u8 = undefined;
    var wide: [1024]u16 = undefined;
    const text = std.fmt.bufPrint(&narrow, fmt, args) catch "(message too long)\r\n";
    // UEFI text output wants NUL-terminated UTF-16 and CR LF line ends
    const n = std.unicode.utf8ToUtf16Le(wide[0 .. wide.len - 1], text) catch 0;
    wide[n] = 0;
    _ = uefi.system_table.con_out.?.outputString(@ptrCast(&wide)) catch {};
}

pub fn main() uefi.Status {
    const bs = uefi.system_table.boot_services.?;
    print("uefi: hello from a Zig UEFI application\r\n", .{});
    print("uefi: firmware revision {x}\r\n", .{uefi.system_table.hdr.revision});

    const info = bs.getMemoryMapInfo() catch return .aborted;
    // the buffer itself is allocated from the map, which may add descriptors: leave room for a few more
    const size = (info.len + 8) * info.descriptor_size;
    const buffer = bs.allocatePool(.loader_data, size) catch return .out_of_resources;
    const map = bs.getMemoryMap(@alignCast(buffer)) catch return .aborted;

    var conventional_pages: u64 = 0;
    var it = map.iterator();
    while (it.next()) |d| {
        if (d.type == .conventional_memory) conventional_pages += d.number_of_pages;
    }
    print("uefi: memory map has {d} descriptors of {d} bytes, {d} KiB conventional\r\n", .{ map.info.len, map.info.descriptor_size, conventional_pages * 4 });
    print("uefi: shutting down\r\n", .{});
    uefi.system_table.runtime_services.resetSystem(.shutdown, .success, null);
}
