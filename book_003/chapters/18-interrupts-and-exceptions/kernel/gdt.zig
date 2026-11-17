//! Our own GDT. The loader's (in entry.s) lives in memory the kernel is allowed to reuse, so the kernel installs its own
//! as soon as it runs. In long mode segmentation is nearly gone: base and limit are ignored, only the L (64-bit) and
//! access bits of the code segment matter.
const cpu = @import("cpu");

pub const code_selector: u16 = 0x08;
pub const data_selector: u16 = 0x10;

var table = [3]u64{
    0, // null
    0x00AF9A000000FFFF, // 0x08: 64-bit code, ring 0
    0x00CF92000000FFFF, // 0x10: data, ring 0
};
var pointer: cpu.TablePointer = undefined;

pub fn init() void {
    pointer = .{ .limit = @sizeOf(@TypeOf(table)) - 1, .base = @intFromPtr(&table) };
    cpu.lgdt(&pointer);
    cpu.reloadSegments(code_selector, data_selector);
}
