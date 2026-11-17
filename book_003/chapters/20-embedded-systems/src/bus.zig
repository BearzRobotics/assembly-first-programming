//! Bit-banged SPI and I2C masters, written once for any pins: the driver is generic over a `Pins` type that says how to set and read
//! the wires. On a microcontroller `Pins` writes GPIO registers; in the unit tests it is a simulation of the bus and of the chip on it.
//!
//! A `Pins` type for SPI has:  sck(level), mosi(level), miso() bool, cs(level), delay().
//! A `Pins` type for I2C has:  sda_set(level), sda_get() bool, scl_set(level), delay().   (level true = the line is released/high)

/// SPI mode 0 (clock idles low, data is sampled on the rising edge), most significant bit first.
pub fn Spi(comptime Pins: type) type {
    return struct {
        pins: Pins,
        const Self = @This();

        pub fn select(self: *Self) void {
            self.pins.cs(false); // chip select is active low
            self.pins.delay();
        }
        pub fn deselect(self: *Self) void {
            self.pins.delay();
            self.pins.cs(true);
            self.pins.delay();
        }

        /// Send one byte and receive one byte: SPI always does both at once.
        pub fn transfer(self: *Self, out: u8) u8 {
            var in: u8 = 0;
            var i: u4 = 0;
            while (i < 8) : (i += 1) {
                self.pins.mosi((out >> @intCast(7 - i)) & 1 == 1); // the data is on the wire before the clock rises
                self.pins.delay();
                self.pins.sck(true);
                self.pins.delay();
                in = in << 1 | @intFromBool(self.pins.miso()); // the device's bit is valid while the clock is high
                self.pins.sck(false);
            }
            return in;
        }
    };
}

/// I2C master (100 kHz class, no clock stretching). Lines are open-drain: "true" releases the line and a pull-up makes it high.
pub fn I2c(comptime Pins: type) type {
    return struct {
        pins: Pins,
        const Self = @This();

        /// START: SDA falls while SCL is high.
        pub fn start(self: *Self) void {
            self.pins.sda_set(true);
            self.pins.scl_set(true);
            self.pins.delay();
            self.pins.sda_set(false);
            self.pins.delay();
            self.pins.scl_set(false);
        }
        /// STOP: SDA rises while SCL is high.
        pub fn stop(self: *Self) void {
            self.pins.sda_set(false);
            self.pins.delay();
            self.pins.scl_set(true);
            self.pins.delay();
            self.pins.sda_set(true);
            self.pins.delay();
        }
        /// Send a byte, most significant bit first; returns true if the device acknowledged (pulled SDA low during the ninth clock).
        pub fn writeByte(self: *Self, b: u8) bool {
            var i: u4 = 0;
            while (i < 8) : (i += 1) {
                self.pins.sda_set((b >> @intCast(7 - i)) & 1 == 1);
                self.pins.delay();
                self.pins.scl_set(true);
                self.pins.delay();
                self.pins.scl_set(false);
            }
            self.pins.sda_set(true); // release SDA so the device can answer
            self.pins.delay();
            self.pins.scl_set(true);
            self.pins.delay();
            const ack = !self.pins.sda_get();
            self.pins.scl_set(false);
            return ack;
        }
        /// Receive a byte; `ack` says whether to acknowledge it (false = "that was the last one").
        pub fn readByte(self: *Self, ack: bool) u8 {
            var v: u8 = 0;
            self.pins.sda_set(true);
            var i: u4 = 0;
            while (i < 8) : (i += 1) {
                self.pins.delay();
                self.pins.scl_set(true);
                self.pins.delay();
                v = v << 1 | @intFromBool(self.pins.sda_get());
                self.pins.scl_set(false);
            }
            self.pins.sda_set(!ack);
            self.pins.delay();
            self.pins.scl_set(true);
            self.pins.delay();
            self.pins.scl_set(false);
            self.pins.sda_set(true);
            return v;
        }
    };
}
