const std = @import("std");
const uefi = std.os.uefi;

pub fn main() uefi.Status {
    _ = uefi.system_table.con_out.?.outputString(std.unicode.utf8ToUtf16LeStringLiteral("hi\r\n")) catch {};
    return .success;
}
