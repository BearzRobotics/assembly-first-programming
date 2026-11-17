//! The global descriptor table: the boot loader gave us a table of its own; we install ours so that nothing depends on it.
//! Three entries: the mandatory null descriptor, a flat 4 GiB ring-0 code segment (selector 0x08), a flat ring-0 data segment (0x10).
const hw = @import("hw.zig");

const Desc = u64;
/// base 0, limit 0xFFFFF in 4 KiB units (4 GiB), 32-bit (D=1), granularity 4 KiB (G=1), present, ring 0, the given type.
fn flat(access: u8) Desc {
    return 0xFFFF | (@as(u64, access) << 40) | (@as(u64, 0xC) << 52) | (@as(u64, 0xF) << 48);
}
var table: [3]Desc align(8) = .{ 0, flat(0x9A), flat(0x92) }; // 0x9A: present, code, readable; 0x92: present, data, writable

const Ptr = packed struct(u48) { limit: u16, base: u32 };
var ptr: Ptr = undefined;

pub const CODE: u16 = 0x08;
pub const DATA: u16 = 0x10;

pub fn load() void {
    ptr = .{ .limit = @sizeOf(@TypeOf(table)) - 1, .base = @intFromPtr(&table) };
    // lgdt, then a far jump (the only way to reload CS), then the data segment registers.
    asm volatile (
        \\lgdt (%[p])
        \\ljmp $0x08, $1f
        \\1:
        \\movw $0x10, %%ax
        \\movw %%ax, %%ds
        \\movw %%ax, %%es
        \\movw %%ax, %%fs
        \\movw %%ax, %%gs
        \\movw %%ax, %%ss
        :
        : [p] "r" (&ptr),
        : .{ .eax = true, .memory = true });
}
pub fn cs() u16 {
    return asm volatile ("movw %%cs, %[r]"
        : [r] "=r" (-> u16),
    );
}
pub fn ds() u16 {
    return asm volatile ("movw %%ds, %[r]"
        : [r] "=r" (-> u16),
    );
}
