//! Exercise 3: SPI mode 3 (CPOL = 1, CPHA = 1): the clock idles HIGH, the master changes the data on the falling edge and the device
//! samples it on the rising edge. The mode-0 driver of the chapter is the starting point.
const std = @import("std");
const ch20 = @import("ch20");

pub fn SpiMode3(comptime Pins: type) type {
    return struct {
        pins: Pins,
        const Self = @This();

        pub fn select(self: *Self) void {
            self.pins.sck(true); // idle high
            self.pins.cs(false);
            self.pins.delay();
        }
        pub fn deselect(self: *Self) void {
            self.pins.delay();
            self.pins.cs(true);
            self.pins.delay();
        }
        pub fn transfer(self: *Self, out: u8) u8 {
            var in: u8 = 0;
            var i: u4 = 0;
            while (i < 8) : (i += 1) {
                self.pins.sck(false); // leading edge (falling): the data changes now
                self.pins.mosi((out >> @intCast(7 - i)) & 1 == 1);
                self.pins.delay();
                self.pins.sck(true); // trailing edge (rising): the data is sampled now
                in = in << 1 | @intFromBool(self.pins.miso());
                self.pins.delay();
            }
            return in;
        }
    };
}

/// A pin recorder: remembers the order of the clock edges and checks the data was stable when the clock rose.
const Recorder = struct {
    sck_level: bool = true,
    mosi_level: bool = false,
    edges: [64]bool = undefined, // true = rising
    n: usize = 0,
    sampled: u8 = 0,
    bit: u4 = 0,
    pub fn sck(self: *Recorder, l: bool) void {
        if (l != self.sck_level) {
            self.edges[self.n] = l;
            self.n += 1;
            if (l) { // rising: the device samples MOSI
                self.sampled = self.sampled << 1 | @intFromBool(self.mosi_level);
                self.bit += 1;
            }
        }
        self.sck_level = l;
    }
    pub fn mosi(self: *Recorder, l: bool) void {
        self.mosi_level = l;
    }
    pub fn miso(self: *Recorder) bool {
        return self.mosi_level; // loopback
    }
    pub fn cs(_: *Recorder, _: bool) void {}
    pub fn delay(_: *Recorder) void {}
};

test "mode 3: the clock idles high, falls first, and the device samples what the master sent" {
    var rec = Recorder{};
    var spi = SpiMode3(ch20.sim.SpiPins(Recorder)){ .pins = .{ .dev = &rec } };
    spi.select();
    try std.testing.expect(rec.sck_level);
    const got = spi.transfer(0xA5);
    try std.testing.expectEqual(@as(u8, 0xA5), got); // loopback
    try std.testing.expectEqual(@as(u8, 0xA5), rec.sampled); // what the device saw on the rising edges
    try std.testing.expectEqual(@as(usize, 16), rec.n); // eight falling and eight rising edges
    try std.testing.expect(!rec.edges[0]); // the first edge is a falling one
    try std.testing.expect(rec.sck_level); // and the clock ends high
    spi.deselect();
}
