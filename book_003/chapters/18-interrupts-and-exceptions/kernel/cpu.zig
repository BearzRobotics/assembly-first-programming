//! The few processor instructions Zig has no syntax for, each wrapped once as a function. This file and isr.zig are the only
//! places in the kernel that contain assembly. (Port input/output lives in the shared serial.zig.)
const serial = @import("serial");

pub const outb = serial.outb;
pub const inb = serial.inb;

pub inline fn cli() void {
    asm volatile ("cli");
}
pub inline fn sti() void {
    asm volatile ("sti");
}
pub inline fn hlt() void {
    asm volatile ("hlt");
}

/// "Enable interrupts, then halt" as ONE statement: `sti` takes effect after the next instruction, so an interrupt cannot slip
/// in between the two and leave us halted with nobody left to wake us.
pub inline fn waitForInterrupt() void {
    asm volatile ("sti; hlt");
}

pub inline fn readCr2() u64 {
    return asm volatile ("mov %%cr2, %[r]"
        : [r] "=r" (-> u64),
    );
}

/// A pointer to a descriptor table, as lgdt/lidt want it: a 16-bit limit followed by a 64-bit base (10 bytes).
pub const TablePointer = packed struct(u80) { limit: u16, base: u64 };

pub inline fn lgdt(p: *const TablePointer) void {
    asm volatile ("lgdt (%[p])"
        :
        : [p] "r" (p),
        : .{ .memory = true });
}

pub inline fn lidt(p: *const TablePointer) void {
    asm volatile ("lidt (%[p])"
        :
        : [p] "r" (p),
        : .{ .memory = true });
}

/// Reload the segment registers after a new GDT: CS can only be changed by a far return (or far jump), so push the new
/// selector and an address and `lretq`.
pub inline fn reloadSegments(code: u16, data: u16) void {
    asm volatile (
        \\ pushq %[code]
        \\ leaq 1f(%%rip), %%rax
        \\ pushq %%rax
        \\ lretq
        \\ 1:
        \\ movw %[data], %%ax
        \\ movw %%ax, %%ds
        \\ movw %%ax, %%es
        \\ movw %%ax, %%ss
        :
        : [code] "r" (@as(u64, code)),
          [data] "r" (data),
        : .{ .rax = true, .memory = true });
}
