//! Just enough of ELF64 to load a program: the file header, the program header table, and the checks that decide whether
//! this loader accepts a file.  The layouts are the ones in the System V gABI and in elf(5); the sizes are asserted below.
const std = @import("std");

pub const Ehdr = extern struct {
    ident: [16]u8,
    type: u16,
    machine: u16,
    version: u32,
    entry: u64,
    phoff: u64,
    shoff: u64,
    flags: u32,
    ehsize: u16,
    phentsize: u16,
    phnum: u16,
    shentsize: u16,
    shnum: u16,
    shstrndx: u16,
};

pub const Phdr = extern struct {
    type: u32,
    flags: u32,
    offset: u64,
    vaddr: u64,
    paddr: u64,
    filesz: u64,
    memsz: u64,
    @"align": u64,
};

comptime {
    std.debug.assert(@sizeOf(Ehdr) == 64 and @sizeOf(Phdr) == 56);
}

pub const ET_EXEC = 2;
pub const ET_DYN = 3;
pub const EM_X86_64 = 62;
pub const PT_LOAD = 1;
pub const PT_INTERP = 3;
pub const PF_X = 1;
pub const PF_W = 2;
pub const PF_R = 4;
pub const page = 4096;
pub const min_vaddr = 0x10000; // vm.mmap_min_addr is 65536 on this machine's kernel: nothing below it can be mapped

pub const Error = error{
    TooShort, BadMagic, Not64Bit, NotLittleEndian, WrongMachine, NotExecutableOrDyn, BadPhdrTable, TooManyLoads,
    NoLoads, SegmentBelowMinimum, SegmentUnaligned, SegmentPastEndOfFile, MemSmallerThanFile, SharedPage, EntryOutsideCode,
};

pub const Load = struct { vaddr: u64, offset: u64, filesz: u64, memsz: u64, flags: u32 };

pub const Image = struct {
    ehdr: Ehdr,
    phdr_buf: [48]Phdr = undefined,
    nphdr: usize = 0,
    loads: [16]Load = undefined,
    nloads: usize = 0,
    interp: ?[]const u8 = null, // the PT_INTERP string, if any (without the NUL)
    pub fn phdrs(self: *const Image) []const Phdr {
        return self.phdr_buf[0..self.nphdr];
    }
    /// True for ET_DYN: addresses in the file are relative to a base address chosen by the loader.
    pub fn is_dyn(self: Image) bool {
        return self.ehdr.type == ET_DYN;
    }
};

pub fn down(x: u64) u64 {
    return x & ~@as(u64, page - 1);
}
pub fn up(x: u64) u64 {
    return (x + page - 1) & ~@as(u64, page - 1);
}

/// `head` holds the start of the file (at least the file header and the program header table), `file_size` is the whole file.
pub fn parse(head: []const u8, file_size: u64) Error!Image {
    if (head.len < @sizeOf(Ehdr)) return error.TooShort;
    const eh: Ehdr = std.mem.bytesToValue(Ehdr, head[0..@sizeOf(Ehdr)]);
    if (!std.mem.eql(u8, eh.ident[0..4], "\x7fELF")) return error.BadMagic;
    if (eh.ident[4] != 2) return error.Not64Bit; // EI_CLASS
    if (eh.ident[5] != 1) return error.NotLittleEndian; // EI_DATA
    if (eh.machine != EM_X86_64) return error.WrongMachine;
    if (eh.type != ET_EXEC and eh.type != ET_DYN) return error.NotExecutableOrDyn;
    if (eh.phentsize != @sizeOf(Phdr) or eh.phoff < @sizeOf(Ehdr) or eh.phoff + @as(u64, eh.phnum) * @sizeOf(Phdr) > head.len)
        return error.BadPhdrTable;
    if (eh.phnum > 48) return error.BadPhdrTable;
    var img: Image = .{ .ehdr = eh };
    for (0..eh.phnum) |i| { // copy each entry out of the byte buffer: the buffer is not aligned for Phdr
        img.phdr_buf[i] = std.mem.bytesToValue(Phdr, head[eh.phoff + i * @sizeOf(Phdr) ..][0..@sizeOf(Phdr)]);
    }
    img.nphdr = eh.phnum;
    for (img.phdrs()) |p| {
        if (p.type == PT_INTERP) {
            if (p.offset + p.filesz > head.len or p.filesz < 2) return error.BadPhdrTable;
            img.interp = head[p.offset..][0 .. p.filesz - 1];
        }
        if (p.type != PT_LOAD) continue;
        if (img.nloads == img.loads.len) return error.TooManyLoads;
        if (p.memsz < p.filesz) return error.MemSmallerThanFile;
        if (p.offset + p.filesz > file_size) return error.SegmentPastEndOfFile;
        if (p.vaddr % page != p.offset % page) return error.SegmentUnaligned; // the file offset and the address must agree modulo the page size
        if (eh.type == ET_EXEC and p.vaddr < min_vaddr) return error.SegmentBelowMinimum;
        img.loads[img.nloads] = .{ .vaddr = p.vaddr, .offset = p.offset, .filesz = p.filesz, .memsz = p.memsz, .flags = p.flags };
        img.nloads += 1;
    }
    if (img.nloads == 0) return error.NoLoads;
    // two segments may not touch the same page: the loader gives each page one set of permissions
    for (img.loads[0..img.nloads], 0..) |a, i| {
        for (img.loads[i + 1 .. img.nloads]) |b| {
            if (down(a.vaddr) < up(b.vaddr + b.memsz) and down(b.vaddr) < up(a.vaddr + a.memsz)) return error.SharedPage;
        }
    }
    var in_code = false;
    for (img.loads[0..img.nloads]) |l| {
        if (l.flags & PF_X != 0 and eh.entry >= l.vaddr and eh.entry < l.vaddr + l.memsz) in_code = true;
    }
    if (!in_code) return error.EntryOutsideCode;
    return img;
}

pub fn describe(e: Error) []const u8 {
    return switch (e) {
        error.TooShort => "the file is shorter than an ELF header",
        error.BadMagic => "not an ELF file (the first four bytes are not 7f 'E' 'L' 'F')",
        error.Not64Bit => "not a 64-bit ELF file (EI_CLASS)",
        error.NotLittleEndian => "not little-endian (EI_DATA)",
        error.WrongMachine => "not x86-64 (e_machine)",
        error.NotExecutableOrDyn => "neither ET_EXEC nor ET_DYN (a relocatable object or a core file?)",
        error.BadPhdrTable => "the program header table or the interpreter string is outside the bytes read",
        error.TooManyLoads => "more than 16 PT_LOAD segments",
        error.NoLoads => "no PT_LOAD segment: nothing to map",
        error.SegmentBelowMinimum => "a segment would be mapped below 0x10000 (vm.mmap_min_addr)",
        error.SegmentUnaligned => "a segment's file offset and address differ modulo the page size",
        error.SegmentPastEndOfFile => "a segment reads past the end of the file",
        error.MemSmallerThanFile => "a segment's memory size is smaller than its file size",
        error.SharedPage => "two segments share a page: this loader gives a page one set of permissions",
        error.EntryOutsideCode => "the entry point is not inside an executable segment",
    };
}

test "sizes and a hand-made header" {
    var head: [64 + 56]u8 = @splat(0);
    @memcpy(head[0..4], "\x7fELF");
    head[4] = 2;
    head[5] = 1;
    std.mem.writeInt(u16, head[16..18], ET_EXEC, .little);
    std.mem.writeInt(u16, head[18..20], EM_X86_64, .little);
    std.mem.writeInt(u64, head[24..32], 0x400100, .little); // entry (inside the segment)
    std.mem.writeInt(u64, head[32..40], 64, .little); // phoff
    std.mem.writeInt(u16, head[54..56], 56, .little); // phentsize
    std.mem.writeInt(u16, head[56..58], 1, .little); // phnum
    const ph = 64;
    std.mem.writeInt(u32, head[ph..][0..4], PT_LOAD, .little);
    std.mem.writeInt(u32, head[ph + 4 ..][0..4], PF_R | PF_X, .little);
    std.mem.writeInt(u64, head[ph + 16 ..][0..8], 0x400000, .little); // vaddr
    std.mem.writeInt(u64, head[ph + 32 ..][0..8], 0x1000, .little); // filesz
    std.mem.writeInt(u64, head[ph + 40 ..][0..8], 0x1000, .little); // memsz
    const img = try parse(&head, 0x1000);
    try std.testing.expectEqual(@as(usize, 1), img.nloads);
    try std.testing.expectError(error.BadMagic, parse("\x00\x00\x00\x00" ++ head[4..].*, 0x1000));
    try std.testing.expectError(error.TooShort, parse(head[0..10], 10));
}
