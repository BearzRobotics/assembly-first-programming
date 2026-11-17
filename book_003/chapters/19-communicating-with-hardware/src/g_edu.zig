//! Guest 3: the EDU device (QEMU's educational PCI device, 1234:11e8): identity, liveness, a factorial, and DMA.
const hw = @import("hw.zig");
const pci = @import("pci.zig");
comptime {
    _ = @import("start.zig");
}

const ID: usize = 0x00;
const LIVENESS: usize = 0x04;
const FACTORIAL: usize = 0x08;
const STATUS: usize = 0x20;
const DMA_SRC: usize = 0x80;
const DMA_DST: usize = 0x88;
const DMA_COUNT: usize = 0x90;
const DMA_CMD: usize = 0x98;
const DEVICE_BUFFER: u32 = 0x40000; // the device's own 4096-byte buffer, at this offset inside its address space for DMA

var guest_buffer: [64]u8 align(16) = undefined;

fn wait(base: usize, reg: usize, bit: u32) bool {
    var n: u32 = 0;
    while (n < 5_000_000) : (n += 1) {
        if (hw.read32(base + reg) & bit == 0) return true; // every iteration is a real load: read32 goes through a volatile pointer
    }
    return false;
}

fn dma(base: usize, src: u32, dst: u32, count: u32, command: u32) bool {
    hw.write32(base + DMA_SRC, src);
    hw.write32(base + DMA_DST, dst);
    hw.write32(base + DMA_COUNT, count);
    hw.compilerBarrier(); // the three registers above must be written before the one that starts the transfer
    hw.write32(base + DMA_CMD, command);
    return wait(base, DMA_CMD, 1);
}

fn roundTrip(base: usize) bool {
    for (&guest_buffer, 0..) |*b, i| b.* = @intCast(i * 3 + 1);
    if (!dma(base, @intFromPtr(&guest_buffer), DEVICE_BUFFER, 64, 0x1)) return false; // RAM -> device buffer
    @memset(&guest_buffer, 0);
    if (!dma(base, DEVICE_BUFFER, @intFromPtr(&guest_buffer), 64, 0x3)) return false; // device buffer -> RAM
    for (guest_buffer, 0..) |b, i| if (b != @as(u8, @intCast(i * 3 + 1))) return false;
    return true;
}

pub fn main() void {
    hw.serialInit();
    hw.puts("guest edu: up\n");
    const loc = pci.find(0x1234, 0x11E8) orelse {
        hw.puts("no EDU device found\n");
        hw.exit(1);
    };
    const bar0 = pci.probeBar(loc, 0).bar;
    hw.print("BAR0: {s}, size {x}\n", .{ @tagName(bar0.kind), bar0.size });
    const base: usize = @intCast(bar0.base);

    hw.print("command register at start: {x:0>4}\n", .{pci.command(loc)});
    pci.setCommand(loc, pci.command(loc) | 0x2); // memory space enable: without it the BAR is not decoded
    hw.print("command register, memory space on: {x:0>4}\n", .{pci.command(loc)});

    hw.print("identification: {x:0>8}\n", .{hw.read32(base + ID)});

    hw.write32(base + LIVENESS, 0x1234_5678);
    hw.print("liveness: wrote 12345678, read {x:0>8}\n", .{hw.read32(base + LIVENESS)});

    hw.write32(base + FACTORIAL, 10);
    const done = wait(base, STATUS, 1);
    hw.print("factorial(10): {d} (computation finished: {s})\n", .{ hw.read32(base + FACTORIAL), if (done) "yes" else "no" });

    hw.print("DMA without bus mastering: round trip intact: {s}\n", .{if (roundTrip(base)) "yes" else "no"});
    pci.setCommand(loc, pci.command(loc) | 0x4); // bus master enable: now the device may read and write RAM
    hw.print("command register, bus master on: {x:0>4}\n", .{pci.command(loc)});
    hw.print("DMA with bus mastering: round trip intact: {s}\n", .{if (roundTrip(base)) "yes" else "no"});
    hw.puts("guest edu: done\n");
    hw.exit(0);
}
