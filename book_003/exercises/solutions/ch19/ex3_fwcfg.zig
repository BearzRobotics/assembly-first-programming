//! Exercise 3: read fw_cfg item 1 (the interface revision / feature bitmap) through ports 0x510 and 0x511.
const c = @import("ch19");
const hw = c.hw;
comptime {
    _ = c.start;
}

pub fn main() void {
    hw.serialInit();
    hw.outw(0x510, 0x0001); // select item FW_CFG_ID
    var v: u32 = 0;
    for (0..4) |i| v |= @as(u32, hw.inb(0x511)) << @intCast(8 * i); // four bytes, least significant first
    hw.print("fw_cfg interface revision bits: {x:0>8}\n", .{v});
    hw.exit(0);
}
