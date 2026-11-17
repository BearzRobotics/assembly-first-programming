//! The interrupt descriptor table: 256 gate descriptors of 16 bytes. The processor indexes it with the vector number.
const cpu = @import("cpu");
const gdt = @import("gdt");
const isr = @import("isr");

/// One 64-bit interrupt gate (Intel SDM Vol. 3, Figure 7-8).
pub const Gate = packed struct(u128) {
    offset_low: u16 = 0,
    selector: u16 = 0,
    ist: u3 = 0, // 0: stay on the current stack
    _zero1: u5 = 0,
    kind: u4 = 0, // 0xE: interrupt gate (clears IF on entry); 0xF: trap gate
    _zero2: u1 = 0,
    dpl: u2 = 0, // who may use `int n`: 0 = only ring 0
    present: bool = false,
    offset_mid: u16 = 0,
    offset_high: u32 = 0,
    _reserved: u32 = 0,

    pub fn interrupt(handler: usize) Gate {
        return .{
            .offset_low = @truncate(handler),
            .selector = gdt.code_selector,
            .kind = 0xE,
            .present = true,
            .offset_mid = @truncate(handler >> 16),
            .offset_high = @truncate(handler >> 32),
        };
    }
};

var table: [256]Gate = @splat(.{});
var pointer: cpu.TablePointer = undefined;

pub fn init() void {
    for (isr.stubs, 0..) |stub, v| table[v] = Gate.interrupt(@intFromPtr(stub));
    pointer = .{ .limit = @sizeOf(@TypeOf(table)) - 1, .base = @intFromPtr(&table) };
    cpu.lidt(&pointer);
}
