//! The contract between the loader and the kernel: one structure, in memory, whose address is passed in `rdi`.
//! Both programs import this file, so they cannot disagree about the layout.
const std = @import("std");

pub const magic: u64 = 0x544F4F42_4F464641; // the bytes "AFFOBOOT" read as a little-endian number

/// One BIOS memory-map entry, exactly as INT 15h/E820 wrote it (24 bytes).
pub const MemEntry = extern struct {
    base: u64,
    length: u64,
    kind: u32,
    attrs: u32,

    pub const usable: u32 = 1;
    pub const reserved: u32 = 2;
    pub const acpi_reclaimable: u32 = 3;
    pub const acpi_nvs: u32 = 4;
    pub const bad: u32 = 5;
};

pub const BootInfo = extern struct {
    magic: u64 = magic,
    version: u32 = 1,
    mmap_count: u32,
    mmap: u64, // address of the first MemEntry
    cmdline: u64, // address of a NUL-terminated string
    kernel_phys_start: u64, // lowest and highest physical address the kernel's segments occupy
    kernel_phys_end: u64,
    boot_drive: u32 = 0,
    _pad: u32 = 0,

    pub fn entries(self: *const BootInfo) []const MemEntry {
        const p: [*]const MemEntry = @ptrFromInt(self.mmap);
        return p[0..self.mmap_count];
    }

    pub fn commandLine(self: *const BootInfo) []const u8 {
        const p: [*:0]const u8 = @ptrFromInt(self.cmdline);
        return std.mem.span(p);
    }
};

comptime {
    std.debug.assert(@sizeOf(MemEntry) == 24);
    std.debug.assert(@sizeOf(BootInfo) == 56);
}
