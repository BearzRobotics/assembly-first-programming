//! Guest 1: port I/O. The serial port, the exit device, the firmware-configuration device, the timer chip, two processor registers.
const hw = @import("hw.zig");
comptime {
    _ = @import("start.zig");
}

pub fn main() void {
    hw.serialInit();
    hw.puts("guest ports: up\n");

    // fw_cfg: selector register 0x510 (16 bits), data register 0x511 (8 bits). Item 0 is the signature.
    hw.outw(0x510, 0x0000);
    var sig: [4]u8 = undefined;
    for (&sig) |*b| b.* = hw.inb(0x511);
    hw.print("fw_cfg signature: {s}\n", .{sig});

    // The PIT (8254), channel 0: program a free-running counter, latch it twice, the counter counts down.
    hw.outb(0x43, 0x34); // channel 0, access lobyte/hibyte, mode 2 (rate generator), binary
    hw.outb(0x40, 0xFF);
    hw.outb(0x40, 0xFF); // reload value 0xFFFF
    const first = latchPit();
    var spin: u32 = 0;
    while (spin < 2000) : (spin += 1) asm volatile ("pause");
    const second = latchPit();
    hw.print("PIT: second read is lower than the first: {s}\n", .{if (second < first) "yes" else "no"});

    const vendor = hw.cpuidVendor();
    hw.print("cpuid vendor: {s}\n", .{vendor});
    hw.print("cr0: {x:0>8}\n", .{hw.readCr0()});
    hw.print("IA32_APIC_BASE (MSR 0x1B): {x:0>16}\n", .{hw.readMsr(0x1B)});
    hw.puts("guest ports: done\n");
    hw.exit(0);
}

fn latchPit() u16 {
    hw.outb(0x43, 0x00); // latch channel 0's count
    const lo = hw.inb(0x40);
    const hi = hw.inb(0x40);
    return @as(u16, hi) << 8 | lo;
}
