//! Host-side tests of the bit-banged drivers against simulations of the chips: a serial flash chip on SPI, an EEPROM on I2C.
const std = @import("std");
const bus = @import("bus.zig");

// ---------------------------------------------------------------- SPI: a flash chip that answers command 0x9F with its id
const FlashId = struct {
    id: [3]u8 = .{ 0xEF, 0x40, 0x18 }, // manufacturer, memory type, capacity (a Winbond W25Q128's JEDEC id)
    sck_level: bool = false,
    cs_level: bool = true,
    mosi_level: bool = false,
    bits_in: u4 = 0, // bits clocked since the byte began
    shift_in: u8 = 0,
    byte_no: u8 = 0, // bytes completed since chip select fell
    command: u8 = 0,
    tx_byte: u8 = 0,
    out_idx: u4 = 0, // which bit of tx_byte is on MISO
    rising: u32 = 0,

    pub fn sck(self: *FlashId, level: bool) void {
        if (self.cs_level) return; // not selected: ignores the clock
        if (level and !self.sck_level) { // rising edge: sample the master's bit
            self.rising += 1;
            self.shift_in = self.shift_in << 1 | @intFromBool(self.mosi_level);
            self.bits_in += 1;
        } else if (!level and self.sck_level) { // falling edge: the chip moves to its next output bit
            if (self.bits_in == 8) { // ...or, after the eighth bit, the byte is complete
                if (self.byte_no == 0) self.command = self.shift_in;
                self.byte_no += 1;
                self.bits_in = 0;
                self.shift_in = 0;
                self.out_idx = 0;
                self.tx_byte = if (self.command == 0x9F and self.byte_no <= 3) self.id[self.byte_no - 1] else 0;
            } else self.out_idx += 1;
        }
        self.sck_level = level;
    }
    pub fn mosi(self: *FlashId, level: bool) void {
        self.mosi_level = level;
    }
    pub fn miso(self: *FlashId) bool {
        return (self.tx_byte >> @intCast(7 - self.out_idx)) & 1 == 1;
    }
    pub fn cs(self: *FlashId, level: bool) void {
        if (!level and self.cs_level) { // selection starts a new command
            self.bits_in = 0;
            self.shift_in = 0;
            self.byte_no = 0;
            self.tx_byte = 0;
            self.out_idx = 0;
        }
        self.cs_level = level;
    }
    pub fn delay(_: *FlashId) void {}
};

/// The simplest "device": MISO wired to MOSI.
pub const Loopback = struct {
    m: bool = false,
    pub fn sck(_: *Loopback, _: bool) void {}
    pub fn mosi(self: *Loopback, level: bool) void {
        self.m = level;
    }
    pub fn miso(self: *Loopback) bool {
        return self.m;
    }
    pub fn cs(_: *Loopback, _: bool) void {}
    pub fn delay(_: *Loopback) void {}
};

// The driver wants a value `Pins` with methods taking `self`: wrap a pointer to the simulation.
pub fn SpiPins(comptime Dev: type) type {
    return struct {
        dev: *Dev,
        pub fn sck(s: @This(), l: bool) void { s.dev.sck(l); }
        pub fn mosi(s: @This(), l: bool) void { s.dev.mosi(l); }
        pub fn miso(s: @This()) bool { return s.dev.miso(); }
        pub fn cs(s: @This(), l: bool) void { s.dev.cs(l); }
        pub fn delay(s: @This()) void { s.dev.delay(); }
    };
}

test "SPI: a byte sent is a byte received through a loopback, for every value" {
    var dev = Loopback{};
    var spi = bus.Spi(SpiPins(Loopback)){ .pins = .{ .dev = &dev } };
    for (0..256) |v| try std.testing.expectEqual(@as(u8, @intCast(v)), spi.transfer(@intCast(v)));
}

test "SPI: command 0x9F reads the flash chip's id" {
    var dev = FlashId{};
    var spi = bus.Spi(SpiPins(FlashId)){ .pins = .{ .dev = &dev } };
    spi.select();
    _ = spi.transfer(0x9F);
    const a = spi.transfer(0);
    const b = spi.transfer(0);
    const c = spi.transfer(0);
    spi.deselect();
    try std.testing.expectEqual([3]u8{ 0xEF, 0x40, 0x18 }, [3]u8{ a, b, c });
    try std.testing.expectEqual(@as(u32, 32), dev.rising); // four bytes, eight clock pulses each
}

test "SPI: an unselected chip ignores the clock" {
    var dev = FlashId{};
    var spi = bus.Spi(SpiPins(FlashId)){ .pins = .{ .dev = &dev } };
    _ = spi.transfer(0x9F);
    try std.testing.expectEqual(@as(u32, 0), dev.rising);
}

// ---------------------------------------------------------------- I2C: a 256-byte EEPROM at address 0x50
pub const Eeprom = struct {
    mem: [256]u8 = @splat(0xFF),
    addr7: u7 = 0x50,
    // the wires
    master_sda: bool = true,
    master_scl: bool = true,
    slave_sda: bool = true,
    // the chip's state
    mode: enum { idle, rx_addr, tx_ack, rx_data, tx_data, rx_ack } = .idle,
    bits: u4 = 0,
    shift: u8 = 0,
    reading: bool = false,
    first_data_is_pointer: bool = false,
    ptr: u8 = 0,
    master_acked: bool = false,
    cur: u8 = 0,
    scl_rises: u32 = 0,
    // for edge detection
    seen_sda: bool = true,
    seen_scl: bool = true,

    fn sda(self: *Eeprom) bool {
        return self.master_sda and self.slave_sda; // open drain: the line is high only if nobody pulls it low
    }
    fn update(self: *Eeprom) void {
        const s = self.sda();
        const c = self.master_scl;
        defer {
            self.seen_sda = self.sda();
            self.seen_scl = c;
        }
        if (c and self.seen_scl) { // SCL high and steady: a change of SDA is a START or a STOP
            if (self.seen_sda and !s) { // falling: START
                self.mode = .rx_addr;
                self.bits = 0;
                self.shift = 0;
                self.slave_sda = true;
            } else if (!self.seen_sda and s) { // rising: STOP
                self.mode = .idle;
                self.slave_sda = true;
            }
        }
        if (c and !self.seen_scl) { // SCL rising: the master's bit (or the master's ack) is valid now
            self.scl_rises += 1;
            switch (self.mode) {
                .rx_addr, .rx_data => {
                    self.shift = self.shift << 1 | @intFromBool(s);
                    self.bits += 1;
                },
                .rx_ack => self.master_acked = !s,
                else => {},
            }
        }
        if (!c and self.seen_scl) { // SCL falling: the chip may change SDA
            switch (self.mode) {
                .rx_addr => if (self.bits == 8) {
                    if (self.shift >> 1 == self.addr7) {
                        self.reading = self.shift & 1 == 1;
                        self.first_data_is_pointer = !self.reading;
                        self.mode = .tx_ack;
                        self.slave_sda = false; // acknowledge
                    } else self.mode = .idle;
                },
                .rx_data => if (self.bits == 8) {
                    if (self.first_data_is_pointer) {
                        self.ptr = self.shift;
                        self.first_data_is_pointer = false;
                    } else {
                        self.mem[self.ptr] = self.shift;
                        self.ptr +%= 1;
                    }
                    self.mode = .tx_ack;
                    self.slave_sda = false;
                },
                .tx_ack => {
                    self.slave_sda = true;
                    if (self.reading) self.beginByte() else {
                        self.mode = .rx_data;
                        self.bits = 0;
                        self.shift = 0;
                    }
                },
                .tx_data => {
                    self.bits += 1;
                    if (self.bits == 8) {
                        self.slave_sda = true;
                        self.mode = .rx_ack;
                    } else self.slave_sda = (self.cur >> @intCast(7 - self.bits)) & 1 == 1;
                },
                .rx_ack => {
                    if (self.master_acked) {
                        self.ptr +%= 1;
                        self.beginByte();
                    } else {
                        self.mode = .idle;
                        self.slave_sda = true;
                    }
                },
                else => {},
            }
        }
    }
    fn beginByte(self: *Eeprom) void {
        self.cur = self.mem[self.ptr];
        self.bits = 0;
        self.mode = .tx_data;
        self.slave_sda = self.cur & 0x80 != 0;
    }

    pub fn sda_set(self: *Eeprom, l: bool) void {
        self.master_sda = l;
        self.update();
    }
    pub fn sda_get(self: *Eeprom) bool {
        return self.sda();
    }
    pub fn scl_set(self: *Eeprom, l: bool) void {
        self.master_scl = l;
        self.update();
    }
    pub fn delay(_: *Eeprom) void {}
};

pub fn I2cPins(comptime Dev: type) type {
    return struct {
        dev: *Dev,
        pub fn sda_set(s: @This(), l: bool) void { s.dev.sda_set(l); }
        pub fn sda_get(s: @This()) bool { return s.dev.sda_get(); }
        pub fn scl_set(s: @This(), l: bool) void { s.dev.scl_set(l); }
        pub fn delay(s: @This()) void { s.dev.delay(); }
    };
}

test "I2C: write three bytes at address 0x10, read them back with a repeated start" {
    var chip = Eeprom{};
    var i2c = bus.I2c(I2cPins(Eeprom)){ .pins = .{ .dev = &chip } };
    i2c.start();
    try std.testing.expect(i2c.writeByte(0x50 << 1 | 0)); // address, write
    try std.testing.expect(i2c.writeByte(0x10)); // the memory pointer
    try std.testing.expect(i2c.writeByte('A'));
    try std.testing.expect(i2c.writeByte('B'));
    try std.testing.expect(i2c.writeByte('C'));
    i2c.stop();
    try std.testing.expectEqualSlices(u8, "ABC", chip.mem[0x10..0x13]);

    i2c.start();
    try std.testing.expect(i2c.writeByte(0x50 << 1 | 0));
    try std.testing.expect(i2c.writeByte(0x10));
    i2c.start(); // repeated start: change direction without letting go of the bus
    try std.testing.expect(i2c.writeByte(0x50 << 1 | 1)); // address, read
    const a = i2c.readByte(true);
    const b = i2c.readByte(true);
    const c = i2c.readByte(false); // the last byte is answered with "no ack"
    i2c.stop();
    try std.testing.expectEqualSlices(u8, "ABC", &[_]u8{ a, b, c });
}

test "I2C: a device at another address does not answer" {
    var chip = Eeprom{};
    var i2c = bus.I2c(I2cPins(Eeprom)){ .pins = .{ .dev = &chip } };
    i2c.start();
    try std.testing.expect(!i2c.writeByte(0x51 << 1 | 0)); // nobody pulls SDA low: the master sees "no ack"
    i2c.stop();
}

test "I2C: one byte costs nine clock pulses" {
    var chip = Eeprom{};
    var i2c = bus.I2c(I2cPins(Eeprom)){ .pins = .{ .dev = &chip } };
    i2c.start();
    const before = chip.scl_rises;
    _ = i2c.writeByte(0x50 << 1 | 0);
    try std.testing.expectEqual(@as(u32, 9), chip.scl_rises - before);
    i2c.stop();
}
