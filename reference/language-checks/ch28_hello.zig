const std = @import("std");
const uefi = std.os.uefi;

pub fn main() uefi.Error!void {
    const con_out = uefi.system_table.con_out.?;
    _ = try con_out.outputString(std.unicode.utf8ToUtf16LeStringLiteral("Hello from Zig!\r\n"));
}
