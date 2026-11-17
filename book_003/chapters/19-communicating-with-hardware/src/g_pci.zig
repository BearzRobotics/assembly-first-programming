//! Guest 2: PCI enumeration. Finds every device on bus 0, prints its identity and class, then sizes every BAR.
const hw = @import("hw.zig");
const pci = @import("pci.zig");
comptime {
    _ = @import("start.zig");
}

fn show(loc: pci.Location, id: pci.Id) void {
    const c = pci.classOf(loc);
    hw.print("{x:0>2}:{x:0>2}.{d} {x:0>4}:{x:0>4} class {x:0>2}{x:0>2} ({s})\n", .{
        loc.bus, @as(u8, loc.dev), @as(u8, loc.func), id.vendor, id.device, c.class, c.subclass, pci.decode.className(c.class, c.subclass),
    });
}

fn showBars(loc: pci.Location, id: pci.Id) void {
    if (id.vendor == 0x8086) return; // the chipset's own functions: not interesting here
    hw.print("{x:0>4}:{x:0>4} command {x:0>4}\n", .{ id.vendor, id.device, pci.command(loc) });
    var i: u3 = 0;
    while (i < 6) : (i += 1) {
        const r = pci.probeBar(loc, i);
        if (r.bar.size == 0) {
            if (r.words == 2) i += 1;
            continue;
        }
        hw.print("  BAR{d} {s} {s}{s} base {x} size {x}\n", .{
            i,
            @tagName(r.bar.kind),
            if (r.bar.is64) "64-bit" else "32-bit",
            if (r.bar.prefetchable) " prefetchable" else "",
            r.bar.base,
            r.bar.size,
        });
        if (r.words == 2) i += 1;
    }
}

pub fn main() void {
    hw.serialInit();
    hw.puts("guest pci: up\n");
    pci.scanBus0(show);
    pci.scanBus0(showBars);
    hw.puts("guest pci: done\n");
    while (true) asm volatile ("hlt"); // stay alive: the test asks QEMU's monitor what it thinks is on the bus
}
