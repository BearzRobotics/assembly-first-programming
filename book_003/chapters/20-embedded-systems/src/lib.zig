//! The chapter's code as one module, so that the exercise solutions (in exercises/solutions/ch20) can use it.
pub const rv = @import("rv.zig");
pub const avr = @import("avr.zig");
pub const bus = @import("bus.zig");
pub const start_avr = @import("start_avr.zig");
pub const sim = @import("bus_test.zig"); // the simulated chips (Eeprom, FlashId, Loopback) and the wrappers that give them to the drivers
