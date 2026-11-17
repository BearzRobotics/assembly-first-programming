// A deliberate mistake: this layout is 24 bytes, not 16. Build it and read the compiler's message (section 3.4).
const std = @import("std");

const Header = extern struct { magic: u32, version: u16, flags: u16, length: u64, extra: u64 };
comptime {
    if (@sizeOf(Header) != 16) @compileError("Header must be 16 bytes: the file format says so");
}

pub fn main() void {}
