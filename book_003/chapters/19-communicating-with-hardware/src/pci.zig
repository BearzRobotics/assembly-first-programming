//! PCI configuration space through I/O ports 0xCF8 (address) and 0xCFC (data): "configuration mechanism #1".
const hw = @import("hw.zig");
pub const decode = @import("pcidecode.zig");

pub fn read32(bus: u8, dev: u5, func: u3, offset: u8) u32 {
    hw.outl(0xCF8, decode.configAddress(bus, dev, func, offset));
    return hw.inl(0xCFC);
}
pub fn write32(bus: u8, dev: u5, func: u3, offset: u8, value: u32) void {
    hw.outl(0xCF8, decode.configAddress(bus, dev, func, offset));
    hw.outl(0xCFC, value);
}

pub const Location = struct { bus: u8, dev: u5, func: u3 };
pub const Id = struct { vendor: u16, device: u16 };

pub fn idOf(l: Location) Id {
    const v = read32(l.bus, l.dev, l.func, 0);
    return .{ .vendor = @truncate(v), .device = @truncate(v >> 16) };
}

/// Visit every function of every device on bus 0 (a function that answers 0xFFFF in the vendor field is absent).
pub fn scanBus0(comptime visit: fn (Location, Id) void) void {
    var dev: u6 = 0;
    while (dev < 32) : (dev += 1) {
        const d: u5 = @intCast(dev);
        if (idOf(.{ .bus = 0, .dev = d, .func = 0 }).vendor == 0xFFFF) continue;
        const header_type: u8 = @truncate(read32(0, d, 0, 0x0C) >> 16);
        const functions: u8 = if (header_type & 0x80 != 0) 8 else 1; // bit 7 of the header type: a multifunction device
        var f: u8 = 0;
        while (f < functions) : (f += 1) {
            const loc = Location{ .bus = 0, .dev = d, .func = @intCast(f) };
            const id = idOf(loc);
            if (id.vendor != 0xFFFF) visit(loc, id);
        }
    }
}

pub fn classOf(l: Location) struct { class: u8, subclass: u8, prog_if: u8 } {
    const v = read32(l.bus, l.dev, l.func, 0x08);
    return .{ .class = @truncate(v >> 24), .subclass = @truncate(v >> 16), .prog_if = @truncate(v >> 8) };
}

/// Bit 0 I/O space, bit 1 memory space, bit 2 bus master: the command register is the low half of the dword at offset 4.
pub fn command(l: Location) u16 {
    return @truncate(read32(l.bus, l.dev, l.func, 0x04));
}
pub fn setCommand(l: Location, value: u16) void {
    const status_and_command = read32(l.bus, l.dev, l.func, 0x04);
    // The upper half is the status register, whose bits are cleared by writing ones: write zeros there.
    _ = status_and_command;
    write32(l.bus, l.dev, l.func, 0x04, value);
}

/// Size one BAR the standard way: switch decoding off, write all ones, read back, restore, switch decoding on.
pub fn probeBar(l: Location, index: u3) struct { bar: decode.Bar, words: u2 } {
    const cmd = command(l);
    setCommand(l, cmd & ~@as(u16, 3));
    const off: u8 = 0x10 + 4 * @as(u8, index);
    const raw = read32(l.bus, l.dev, l.func, off);
    write32(l.bus, l.dev, l.func, off, 0xFFFF_FFFF);
    const probe = read32(l.bus, l.dev, l.func, off);
    write32(l.bus, l.dev, l.func, off, raw);
    var raw_hi: u32 = 0;
    var probe_hi: u32 = 0;
    var words: u2 = 1;
    if (raw & 1 == 0 and (raw >> 1) & 3 == 2 and index < 5) { // a 64-bit memory BAR uses the next BAR register for its upper half
        raw_hi = read32(l.bus, l.dev, l.func, off + 4);
        write32(l.bus, l.dev, l.func, off + 4, 0xFFFF_FFFF);
        probe_hi = read32(l.bus, l.dev, l.func, off + 4);
        write32(l.bus, l.dev, l.func, off + 4, raw_hi);
        words = 2;
    }
    setCommand(l, cmd);
    return .{ .bar = decode.decodeBar(raw, probe, raw_hi, probe_hi), .words = words };
}

pub fn find(vendor: u16, device: u16) ?Location {
    var dev: u6 = 0;
    while (dev < 32) : (dev += 1) {
        const loc = Location{ .bus = 0, .dev = @intCast(dev), .func = 0 };
        const id = idOf(loc);
        if (id.vendor == vendor and id.device == device) return loc;
    }
    return null;
}
