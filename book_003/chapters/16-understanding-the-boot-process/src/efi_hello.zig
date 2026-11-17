//! The smallest UEFI application: write one line through the firmware's console and return. The firmware calls `main`.
const std = @import("std");
const uefi = std.os.uefi;

pub fn main() uefi.Status {
    const out = uefi.system_table.con_out.?;
    _ = out.outputString(std.unicode.utf8ToUtf16LeStringLiteral("uefi: the firmware ran this program\r\n")) catch return .aborted;
    uefi.system_table.runtime_services.resetSystem(.shutdown, .success, null);
}
