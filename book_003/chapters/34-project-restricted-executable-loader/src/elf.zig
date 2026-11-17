//! Reading and judging an ELF file: no system calls, no allocation, only bytes in and a verdict out.  The loader accepts a
//! small, well-defined subset of ELF (section 34.2 of the chapter) and refuses everything else with a named reason.
const std = @import("std");

/// Why a file is refused.  The names are part of the loader's interface: the acceptance test looks for them.
pub const Code = enum {
    E_SIZE, // the file is larger than the loader reads (16 MiB)
    E_TRUNC, // the file ends before a structure it describes
    E_MAGIC, // not an ELF file
    E_CLASS, // not 64-bit
    E_DATA, // not little-endian
    E_VERSION, // not ELF version 1
    E_TYPE, // not an executable (ET_EXEC) or position-independent executable (ET_DYN)
    E_MACHINE, // not x86-64
    E_PHENT, // the program-header entry size is not 56
    E_PHNUM, // no program headers, or more than 16
    E_PHTYPE, // a program-header type this loader does not know
    E_INTERP, // asks for a dynamic linker (PT_INTERP)
    E_TLS, // uses thread-local storage (PT_TLS)
    E_NLOAD, // no loadable segment, or more than 4
    E_SEGFILE, // a segment's file bytes are outside the file, or larger than its memory size
    E_SEGALIGN, // a segment's address and file offset disagree modulo the page size
    E_SEGRANGE, // a segment's address range is not acceptable
    E_WX, // a segment (or the stack) is both writable and executable
    E_OVERLAP, // two segments share a page
    E_ENTRY, // the entry point is not inside an executable segment
    E_DYNAMIC, // the dynamic section asks for something this loader does not do
    E_RELOC, // a relocation type this loader does not apply
    E_RELOCRANGE, // a relocation writes outside the writable segments
};

pub fn explain(c: Code) []const u8 {
    return switch (c) {
        .E_SIZE => "file is larger than 16 MiB",
        .E_TRUNC => "file is shorter than the structures it describes",
        .E_MAGIC => "not an ELF file (the first four bytes are not 0x7f 'E' 'L' 'F')",
        .E_CLASS => "not a 64-bit ELF file",
        .E_DATA => "not a little-endian ELF file",
        .E_VERSION => "not ELF version 1",
        .E_TYPE => "only executables (ET_EXEC) and position-independent executables (ET_DYN) are supported",
        .E_MACHINE => "only x86-64 programs are supported",
        .E_PHENT => "the program-header entry size is not 56",
        .E_PHNUM => "the number of program headers must be from 1 to 16",
        .E_PHTYPE => "an unsupported program-header type",
        .E_INTERP => "the program asks for a dynamic linker (PT_INTERP); dynamically linked programs are not supported",
        .E_TLS => "the program uses thread-local storage (PT_TLS), which needs a thread pointer this loader does not set up",
        .E_NLOAD => "the number of loadable segments must be from 1 to 4",
        .E_SEGFILE => "a loadable segment's file bytes are outside the file or larger than its size in memory",
        .E_SEGALIGN => "a loadable segment's address and file offset differ modulo the page size",
        .E_SEGRANGE => "a loadable segment's address range is not acceptable (below 64 KiB, above 2^46, or too big)",
        .E_WX => "a segment would be both writable and executable",
        .E_OVERLAP => "two loadable segments share a page",
        .E_ENTRY => "the entry point is not inside an executable loadable segment",
        .E_DYNAMIC => "the dynamic section asks for something this loader does not do",
        .E_RELOC => "a relocation type this loader does not apply (only R_X86_64_RELATIVE is supported)",
        .E_RELOCRANGE => "a relocation would write outside the writable segments",
    };
}

pub const Refusal = struct { code: Code, detail: u64 = 0 };

pub const MAX_FILE: usize = 16 * 1024 * 1024;
pub const MAX_SPAN: u64 = 64 * 1024 * 1024;
pub const MIN_ADDR: u64 = 0x10000;
pub const MAX_ADDR: u64 = 1 << 46;
const PAGE: u64 = 4096;

pub const PF_X = 1;
pub const PF_W = 2;
pub const PF_R = 4;

pub const Load = struct { vaddr: u64, offset: u64, filesz: u64, memsz: u64, flags: u32 };
pub const Kind = enum { exec, dyn };

pub const Plan = struct {
    kind: Kind,
    entry: u64,
    loads: [4]Load = undefined,
    n_load: usize = 0,
    lo: u64 = 0, // the first page used, relative to the base
    hi: u64 = 0, // one past the last page used
    phoff: u64,
    phnum: u16,
    phdr_vaddr: ?u64 = null, // where the program headers are in memory, if they are inside a loadable segment
    rela: []const u8 = &.{}, // the relocation table, as bytes of the file
    n_rela: usize = 0,
};

pub const Result = union(enum) { ok: Plan, refused: Refusal };

fn rd16(b: []const u8, o: usize) u16 {
    return std.mem.readInt(u16, b[o..][0..2], .little);
}
fn rd32(b: []const u8, o: usize) u32 {
    return std.mem.readInt(u32, b[o..][0..4], .little);
}
fn rd64(b: []const u8, o: usize) u64 {
    return std.mem.readInt(u64, b[o..][0..8], .little);
}

fn refuse(code: Code, detail: u64) Result {
    return .{ .refused = .{ .code = code, .detail = detail } };
}

const PT_NULL = 0;
const PT_LOAD = 1;
const PT_DYNAMIC = 2;
const PT_INTERP = 3;
const PT_NOTE = 4;
const PT_PHDR = 6;
const PT_TLS = 7;
const PT_GNU_EH_FRAME = 0x6474e550;
const PT_GNU_STACK = 0x6474e551;
const PT_GNU_RELRO = 0x6474e552;

// the dynamic tags that a static-PIE program carries and that need nothing from the loader but the relocation table
const DT_NULL = 0;
const DT_HASH = 4;
const DT_STRTAB = 5;
const DT_SYMTAB = 6;
const DT_RELA = 7;
const DT_RELASZ = 8;
const DT_RELAENT = 9;
const DT_STRSZ = 10;
const DT_SYMENT = 11;
const DT_DEBUG = 21;
const DT_FLAGS = 30;
const DT_GNU_HASH = 0x6ffffef5;
const DT_FLAGS_1 = 0x6ffffffb;
const DT_RELACOUNT = 0x6ffffff9;

const R_X86_64_NONE = 0;
const R_X86_64_RELATIVE = 8;

/// The file offset of the byte at virtual address `v` (relative to the base), if a loadable segment holds it in its file bytes.
fn file_offset(plan: *const Plan, v: u64, len: u64) ?u64 {
    for (plan.loads[0..plan.n_load]) |l| {
        if (v >= l.vaddr and v + len <= l.vaddr + l.filesz) return l.offset + (v - l.vaddr);
    }
    return null;
}

pub fn parse(bytes: []const u8) Result {
    return parse_with(bytes, true);
}

/// `check_wx` is false only in the control loader `rload-allow_wx`, which must be caught by the acceptance test.
pub fn parse_with(bytes: []const u8, check_wx: bool) Result {
    if (bytes.len > MAX_FILE) return refuse(.E_SIZE, bytes.len);
    if (bytes.len < 64) return refuse(.E_TRUNC, bytes.len);
    if (!std.mem.eql(u8, bytes[0..4], "\x7fELF")) return refuse(.E_MAGIC, 0);
    if (bytes[4] != 2) return refuse(.E_CLASS, bytes[4]);
    if (bytes[5] != 1) return refuse(.E_DATA, bytes[5]);
    if (bytes[6] != 1 or rd32(bytes, 20) != 1) return refuse(.E_VERSION, bytes[6]);
    const etype = rd16(bytes, 16);
    if (etype != 2 and etype != 3) return refuse(.E_TYPE, etype);
    const machine = rd16(bytes, 18);
    if (machine != 62) return refuse(.E_MACHINE, machine);
    const entry = rd64(bytes, 24);
    const phoff = rd64(bytes, 32);
    const phentsize = rd16(bytes, 54);
    const phnum = rd16(bytes, 56);
    if (phentsize != 56) return refuse(.E_PHENT, phentsize);
    if (phnum < 1 or phnum > 16) return refuse(.E_PHNUM, phnum);
    if (phoff > bytes.len or phoff + @as(u64, phnum) * 56 > bytes.len) return refuse(.E_TRUNC, phoff);

    var plan = Plan{ .kind = if (etype == 2) .exec else .dyn, .entry = entry, .phoff = phoff, .phnum = phnum };
    var dyn_vaddr: ?u64 = null;
    var dyn_size: u64 = 0;
    var phdr_seen: ?u64 = null;

    // pass 1: what kinds of segment are there, and is each acceptable on its own
    for (0..phnum) |i| {
        const o: usize = @intCast(phoff + i * 56);
        const ptype = rd32(bytes, o);
        const flags = rd32(bytes, o + 4);
        const p_offset = rd64(bytes, o + 8);
        const p_vaddr = rd64(bytes, o + 16);
        const p_filesz = rd64(bytes, o + 32);
        const p_memsz = rd64(bytes, o + 40);
        switch (ptype) {
            PT_NULL, PT_NOTE, PT_GNU_EH_FRAME, PT_GNU_RELRO => {},
            PT_PHDR => phdr_seen = p_vaddr,
            PT_GNU_STACK => if (flags & PF_X != 0) return refuse(.E_WX, i),
            PT_INTERP => return refuse(.E_INTERP, i),
            PT_TLS => return refuse(.E_TLS, i),
            PT_DYNAMIC => {
                dyn_vaddr = p_vaddr;
                dyn_size = p_filesz;
            },
            PT_LOAD => {
                if (plan.n_load == 4) return refuse(.E_NLOAD, 5);
                if (p_filesz > p_memsz or p_offset > bytes.len or p_filesz > bytes.len - p_offset) return refuse(.E_SEGFILE, i);
                if (p_vaddr % PAGE != p_offset % PAGE) return refuse(.E_SEGALIGN, i);
                if (check_wx and flags & PF_W != 0 and flags & PF_X != 0) return refuse(.E_WX, i);
                if (p_memsz > MAX_SPAN or p_vaddr > MAX_ADDR or p_vaddr + p_memsz > MAX_ADDR) return refuse(.E_SEGRANGE, i);
                if (plan.kind == .exec and p_vaddr < MIN_ADDR) return refuse(.E_SEGRANGE, i);
                plan.loads[plan.n_load] = .{ .vaddr = p_vaddr, .offset = p_offset, .filesz = p_filesz, .memsz = p_memsz, .flags = flags };
                plan.n_load += 1;
            },
            else => return refuse(.E_PHTYPE, ptype),
        }
    }
    if (plan.n_load == 0) return refuse(.E_NLOAD, 0);

    // pass 2: the segments together
    var lo: u64 = std.math.maxInt(u64);
    var hi: u64 = 0;
    for (plan.loads[0..plan.n_load], 0..) |a, i| {
        const a_lo = a.vaddr & ~(PAGE - 1);
        const a_hi = (a.vaddr + a.memsz + PAGE - 1) & ~(PAGE - 1);
        lo = @min(lo, a_lo);
        hi = @max(hi, a_hi);
        for (plan.loads[i + 1 .. plan.n_load]) |b| {
            const b_lo = b.vaddr & ~(PAGE - 1);
            const b_hi = (b.vaddr + b.memsz + PAGE - 1) & ~(PAGE - 1);
            if (a_lo < b_hi and b_lo < a_hi) return refuse(.E_OVERLAP, i);
        }
    }
    if (hi - lo > MAX_SPAN) return refuse(.E_SEGRANGE, hi - lo);
    plan.lo = lo;
    plan.hi = hi;
    var entry_ok = false;
    for (plan.loads[0..plan.n_load]) |l| {
        if (l.flags & PF_X != 0 and entry >= l.vaddr and entry < l.vaddr + l.memsz) entry_ok = true;
    }
    if (!entry_ok) return refuse(.E_ENTRY, entry);
    if (phdr_seen) |v| {
        plan.phdr_vaddr = v;
    } else {
        // no PT_PHDR: if the headers are inside the bytes of a loaded segment, they are at (that segment's address + their offset)
        for (plan.loads[0..plan.n_load]) |l| {
            if (phoff >= l.offset and phoff + @as(u64, phnum) * 56 <= l.offset + l.filesz) plan.phdr_vaddr = l.vaddr + (phoff - l.offset);
        }
    }

    // pass 3: the dynamic section, if any: only the relocation table may be asked for
    if (dyn_vaddr) |dv| {
        const off = file_offset(&plan, dv, 0) orelse return refuse(.E_DYNAMIC, dv);
        var rela_v: ?u64 = null;
        var rela_sz: u64 = 0;
        var n: usize = 0;
        while (n * 16 + 16 <= dyn_size and n < 64) : (n += 1) {
            const o: usize = @intCast(off + n * 16);
            if (o + 16 > bytes.len) return refuse(.E_TRUNC, o);
            const tag = rd64(bytes, o);
            const val = rd64(bytes, o + 8);
            switch (tag) {
                DT_NULL => break,
                DT_HASH, DT_GNU_HASH, DT_STRTAB, DT_SYMTAB, DT_STRSZ, DT_SYMENT, DT_DEBUG, DT_FLAGS, DT_FLAGS_1, DT_RELACOUNT => {},
                DT_RELA => rela_v = val,
                DT_RELASZ => rela_sz = val,
                DT_RELAENT => if (val != 24) return refuse(.E_DYNAMIC, tag),
                else => return refuse(.E_DYNAMIC, tag),
            }
        }
        if (rela_sz != 0) {
            if (plan.kind == .exec) return refuse(.E_RELOC, 0); // a program at fixed addresses has nothing to relocate
            const rv = rela_v orelse return refuse(.E_DYNAMIC, DT_RELA);
            const ro = file_offset(&plan, rv, rela_sz) orelse return refuse(.E_DYNAMIC, rv);
            if (rela_sz % 24 != 0) return refuse(.E_DYNAMIC, rela_sz);
            plan.rela = bytes[@intCast(ro)..@intCast(ro + rela_sz)];
            plan.n_rela = @intCast(rela_sz / 24);
            // every entry must be one we can apply, and must land in a writable segment
            for (0..plan.n_rela) |k| {
                const info = rd64(plan.rela, k * 24 + 8);
                const target = rd64(plan.rela, k * 24);
                const rtype: u32 = @truncate(info);
                if (rtype == R_X86_64_NONE) continue;
                if (rtype != R_X86_64_RELATIVE) return refuse(.E_RELOC, rtype);
                var inside = false;
                for (plan.loads[0..plan.n_load]) |l| {
                    if (l.flags & PF_W != 0 and target >= l.vaddr and target + 8 <= l.vaddr + l.memsz) inside = true;
                }
                if (!inside) return refuse(.E_RELOCRANGE, target);
            }
        }
    }
    return .{ .ok = plan };
}

// ------------------------------------------------------------------------------------------------------------------------
// tests: a minimal ELF file built in memory, then broken one field at a time

fn minimal(buf: []u8) void {
    @memset(buf, 0);
    @memcpy(buf[0..4], "\x7fELF");
    buf[4] = 2;
    buf[5] = 1;
    buf[6] = 1;
    std.mem.writeInt(u16, buf[16..18], 2, .little); // ET_EXEC
    std.mem.writeInt(u16, buf[18..20], 62, .little);
    std.mem.writeInt(u32, buf[20..24], 1, .little);
    std.mem.writeInt(u64, buf[24..32], 0x400078, .little); // entry
    std.mem.writeInt(u64, buf[32..40], 64, .little); // phoff
    std.mem.writeInt(u16, buf[52..54], 64, .little);
    std.mem.writeInt(u16, buf[54..56], 56, .little);
    std.mem.writeInt(u16, buf[56..58], 1, .little);
    const p = buf[64..120];
    std.mem.writeInt(u32, p[0..4], PT_LOAD, .little);
    std.mem.writeInt(u32, p[4..8], PF_R | PF_X, .little);
    std.mem.writeInt(u64, p[8..16], 0, .little); // offset
    std.mem.writeInt(u64, p[16..24], 0x400000, .little); // vaddr
    std.mem.writeInt(u64, p[32..40], 0x100, .little); // filesz
    std.mem.writeInt(u64, p[40..48], 0x100, .little); // memsz
}

test "a minimal executable is accepted" {
    var buf: [0x100]u8 = undefined;
    minimal(&buf);
    const r = parse(&buf);
    try std.testing.expect(r == .ok);
    try std.testing.expectEqual(@as(u64, 0x400000), r.ok.lo);
    try std.testing.expectEqual(@as(u64, 0x401000), r.ok.hi);
}

fn expect_refused(buf: []const u8, code: Code) !void {
    const r = parse(buf);
    try std.testing.expect(r == .refused);
    try std.testing.expectEqual(code, r.refused.code);
}

test "each field of the header is checked" {
    var buf: [0x100]u8 = undefined;
    minimal(&buf);
    buf[0] = 0;
    try expect_refused(&buf, .E_MAGIC);
    minimal(&buf);
    buf[4] = 1;
    try expect_refused(&buf, .E_CLASS);
    minimal(&buf);
    buf[5] = 2;
    try expect_refused(&buf, .E_DATA);
    minimal(&buf);
    std.mem.writeInt(u16, buf[16..18], 1, .little);
    try expect_refused(&buf, .E_TYPE);
    minimal(&buf);
    std.mem.writeInt(u16, buf[18..20], 183, .little);
    try expect_refused(&buf, .E_MACHINE);
    minimal(&buf);
    std.mem.writeInt(u16, buf[54..56], 32, .little);
    try expect_refused(&buf, .E_PHENT);
    try expect_refused(buf[0..40], .E_TRUNC);
}

test "each segment is checked" {
    var buf: [0x100]u8 = undefined;
    minimal(&buf);
    std.mem.writeInt(u32, buf[68..72], PF_R | PF_W | PF_X, .little);
    try expect_refused(&buf, .E_WX);
    minimal(&buf);
    std.mem.writeInt(u64, buf[96..104], 0x200, .little); // filesz beyond the file
    std.mem.writeInt(u64, buf[104..112], 0x200, .little);
    try expect_refused(&buf, .E_SEGFILE);
    minimal(&buf);
    std.mem.writeInt(u64, buf[80..88], 0x400010, .little); // vaddr % 4096 != offset % 4096
    try expect_refused(&buf, .E_SEGALIGN);
    minimal(&buf);
    std.mem.writeInt(u64, buf[80..88], 0x1000, .little); // below 64 KiB
    std.mem.writeInt(u64, buf[24..32], 0x1000, .little);
    try expect_refused(&buf, .E_SEGRANGE);
    minimal(&buf);
    std.mem.writeInt(u64, buf[24..32], 0x500000, .little); // entry elsewhere
    try expect_refused(&buf, .E_ENTRY);
    minimal(&buf);
    std.mem.writeInt(u32, buf[64..68], PT_INTERP, .little);
    try expect_refused(&buf, .E_INTERP);
    std.mem.writeInt(u32, buf[64..68], PT_TLS, .little);
    try expect_refused(&buf, .E_TLS);
    std.mem.writeInt(u32, buf[64..68], 0x70000000, .little);
    try expect_refused(&buf, .E_PHTYPE);
}
