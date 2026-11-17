//! 32-bit paging, no PAE: one page directory, two page tables.  The first 4 MiB are identity-mapped (virtual address = physical
//! address) so the kernel, its stack and the boot information keep working when paging is switched on.  The 4 MiB at 8 MiB are
//! reserved in the directory but every entry of their table is "not present": the first access to each page faults, and the
//! page-fault handler maps it (demand paging in miniature).
const hw = @import("hw.zig");
const logic = @import("logic.zig");

pub const DEMAND_BASE: u32 = 0x0080_0000;
pub const DEMAND_SIZE: u32 = 0x0040_0000;

const P: u32 = 1; // present
const RW: u32 = 2; // writable

var directory: [1024]u32 align(4096) = @splat(0);
var table_low: [1024]u32 align(4096) = @splat(0);
var table_demand: [1024]u32 align(4096) = @splat(0);

pub fn enable() u32 {
    for (&table_low, 0..) |*e, i| e.* = @as(u32, @intCast(i)) * 4096 | P | RW;
    directory[logic.dir_index(0)] = @intFromPtr(&table_low) | P | RW;
    directory[logic.dir_index(DEMAND_BASE)] = @intFromPtr(&table_demand) | P | RW;
    const cr3: u32 = @intFromPtr(&directory);
    hw.writeCr3(cr3);
    hw.writeCr0(hw.readCr0() | 0x8000_0000); // CR0.PG
    return cr3;
}

pub fn in_demand_region(addr: u32) bool {
    return addr >= DEMAND_BASE and addr < DEMAND_BASE + DEMAND_SIZE;
}

/// Map the page that contains `addr` onto the physical page with the same number.
pub fn map_page(addr: u32) void {
    const page = addr & ~@as(u32, 0xFFF);
    table_demand[logic.table_index(addr)] = page | P | RW;
    hw.invlpg(page);
}
