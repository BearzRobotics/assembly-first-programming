//! Exercise 5: the EDU device's buffer holds 4096 bytes. What happens to a DMA of 4096 bytes? Of 4097? Of 5000?
const c = @import("ch19");
const hw = c.hw;
const pci = c.pci;
comptime {
    _ = c.start;
}

var src: [5000]u8 align(16) = undefined;
var dst: [5000]u8 align(16) = undefined;

fn finished(base: usize) bool {
    var n: u32 = 0;
    while (n < 2_000_000) : (n += 1) if (hw.read32(base + 0x98) & 1 == 0) return true;
    return false;
}

/// DMA `n` bytes RAM -> device buffer -> RAM; true if all of them came back.
fn roundTrip(base: usize, n: u32) bool {
    for (src[0..n], 0..) |*b, i| b.* = @intCast(1 + (i * 7 + 3) % 200); // never 0xEE, the byte the destination starts with
    @memset(dst[0..n], 0xEE);
    inline for (.{ .{ @intFromPtr(&src), @as(u32, 0x40000), @as(u32, 1) }, .{ @as(u32, 0x40000), @intFromPtr(&dst), @as(u32, 3) } }) |t| {
        hw.write32(base + 0x80, @intCast(t[0]));
        hw.write32(base + 0x88, @intCast(t[1]));
        hw.write32(base + 0x90, n);
        hw.compilerBarrier();
        hw.write32(base + 0x98, t[2]);
        if (!finished(base)) return false;
    }
    for (src[0..n], dst[0..n]) |a, b| if (a != b) return false;
    return true;
}

pub fn main() void {
    hw.serialInit();
    const loc = pci.find(0x1234, 0x11E8).?;
    const base: usize = @intCast(pci.probeBar(loc, 0).bar.base);
    pci.setCommand(loc, pci.command(loc) | 0x6); // memory space and bus master
    for ([_]u32{ 64, 4096, 4097, 5000 }) |n| hw.print("DMA of {d} bytes: round trip intact: {s}\n", .{ n, if (roundTrip(base, n)) "yes" else "no" });
    hw.exit(0);
}
