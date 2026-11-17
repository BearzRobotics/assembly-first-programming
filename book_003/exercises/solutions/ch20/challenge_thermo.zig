//! Independent challenge: read a temperature sensor over I2C. The chip is a TMP102-style thermometer at address 0x48: write the pointer
//! byte 0 (the temperature register), then read two bytes. The register holds a 12-bit two's-complement number, left-justified in the
//! 16 bits (the low four bits are zero), in units of 1/16 degree Celsius. Return the temperature in sixteenths of a degree.
const std = @import("std");
const ch20 = @import("ch20");

pub fn readTemperature(i2c: anytype) !i16 {
    i2c.start();
    if (!i2c.writeByte(0x48 << 1 | 0)) {
        i2c.stop();
        return error.NoDevice;
    }
    if (!i2c.writeByte(0x00)) { // pointer register 0: the temperature
        i2c.stop();
        return error.NoDevice;
    }
    i2c.start(); // repeated start, then read
    if (!i2c.writeByte(0x48 << 1 | 1)) {
        i2c.stop();
        return error.NoDevice;
    }
    const hi = i2c.readByte(true);
    const lo = i2c.readByte(false);
    i2c.stop();
    const raw: i16 = @bitCast(@as(u16, hi) << 8 | lo);
    return raw >> 4; // arithmetic shift: keeps the sign
}

fn chipWith(addr: u7, hi: u8, lo: u8) ch20.sim.Eeprom {
    var chip = ch20.sim.Eeprom{ .addr7 = addr };
    chip.mem[0] = hi;
    chip.mem[1] = lo;
    return chip;
}

test "+25.0625 C reads as 401 sixteenths" {
    var chip = chipWith(0x48, 0x19, 0x10);
    var i2c = ch20.bus.I2c(ch20.sim.I2cPins(ch20.sim.Eeprom)){ .pins = .{ .dev = &chip } };
    try std.testing.expectEqual(@as(i16, 401), try readTemperature(&i2c));
}

test "-5.5 C reads as -88 sixteenths" {
    var chip = chipWith(0x48, 0xFA, 0x80);
    var i2c = ch20.bus.I2c(ch20.sim.I2cPins(ch20.sim.Eeprom)){ .pins = .{ .dev = &chip } };
    try std.testing.expectEqual(@as(i16, -88), try readTemperature(&i2c));
}

test "a missing sensor is reported, not read as zero" {
    var chip = chipWith(0x49, 0x19, 0x10); // the chip answers at another address
    var i2c = ch20.bus.I2c(ch20.sim.I2cPins(ch20.sim.Eeprom)){ .pins = .{ .dev = &chip } };
    try std.testing.expectError(error.NoDevice, readTemperature(&i2c));
}
