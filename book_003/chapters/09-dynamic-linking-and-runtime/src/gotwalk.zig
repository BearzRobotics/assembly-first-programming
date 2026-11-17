//! gotwalk: look at a running program's own PLT/GOT.  The dynamic section of the main program tells where its jump-slot
//! relocations are (DT_JMPREL); each one names a symbol and a GOT slot.  With lazy binding the slot starts out pointing back
//! into the program's PLT; the first call makes the dynamic loader look the symbol up and overwrite the slot.
const std = @import("std");
const c = std.c;

extern fn greet_version() u32;
extern fn greet(cfg: *const Config, buf: [*]u8, len: usize, name: [*:0]const u8) usize;
const Config = extern struct { verbosity: u32 };
const DlInfo = extern struct { fname: ?[*:0]const u8, fbase: ?*anyopaque, sname: ?[*:0]const u8, saddr: ?*anyopaque };
extern "c" fn dladdr(addr: ?*const anyopaque, info: *DlInfo) c_int;

const Dyn = extern struct { tag: i64, val: u64 };
const Rela = extern struct { offset: u64, info: u64, addend: i64 };
const Sym = extern struct { name: u32, info: u8, other: u8, shndx: u16, value: u64, size: u64 };

const DT_PLTRELSZ = 2;
const DT_STRTAB = 5;
const DT_SYMTAB = 6;
const DT_JMPREL = 23;
const R_X86_64_JUMP_SLOT = 7;

const State = struct { w: *std.Io.Writer, names: []const []const u8 };

fn basename(p: []const u8) []const u8 {
    return if (std.mem.lastIndexOfScalar(u8, p, '/')) |i| p[i + 1 ..] else p;
}

fn callback(info: *c.dl_phdr_info, _: usize, data: ?*anyopaque) callconv(.c) c_int {
    const st: *State = @ptrCast(@alignCast(data));
    const bias = info.addr;
    var dynamic: ?[*]const Dyn = null;
    var lo: u64 = std.math.maxInt(u64);
    var hi: u64 = 0;
    for (info.phdr[0..info.phnum]) |p| {
        if (p.type == .DYNAMIC) dynamic = @ptrFromInt(bias + p.vaddr);
        if (p.type == .LOAD) {
            lo = @min(lo, bias + p.vaddr);
            hi = @max(hi, bias + p.vaddr + p.memsz);
        }
    }
    var jmprel: u64 = 0;
    var size: u64 = 0;
    var symtab: u64 = 0;
    var strtab: u64 = 0;
    var i: usize = 0;
    while (dynamic.?[i].tag != 0) : (i += 1) {
        const v = dynamic.?[i].val;
        switch (dynamic.?[i].tag) {
            DT_JMPREL => jmprel = v,
            DT_PLTRELSZ => size = v,
            DT_SYMTAB => symtab = v,
            DT_STRTAB => strtab = v,
            else => {},
        }
    }
    // the loader may or may not have relocated these pointers in place: an address below the load bias is still a link-time address
    if (jmprel < bias) jmprel += bias;
    if (symtab < bias) symtab += bias;
    if (strtab < bias) strtab += bias;
    const relas: [*]const Rela = @ptrFromInt(jmprel);
    const syms: [*]const Sym = @ptrFromInt(symtab);
    for (relas[0 .. size / @sizeOf(Rela)]) |r| {
        if (r.info & 0xffffffff != R_X86_64_JUMP_SLOT) continue;
        const sym = syms[r.info >> 32];
        const name = std.mem.span(@as([*:0]const u8, @ptrFromInt(strtab + sym.name)));
        var wanted = false;
        for (st.names) |n| if (std.mem.eql(u8, n, name)) {
            wanted = true;
        };
        if (!wanted) continue; // this program imports over a hundred functions (the standard library's start-up code uses them): show only the ones asked for
        const slot: *const u64 = @ptrFromInt(bias + r.offset);
        if (slot.* >= lo and slot.* < hi) {
            st.w.print("  {s: <14} slot -> inside the program (the PLT stub: not resolved yet)\n", .{name}) catch {};
        } else {
            var di: DlInfo = undefined;
            const where = if (dladdr(@ptrFromInt(slot.*), &di) != 0 and di.fname != null) basename(std.mem.span(di.fname.?)) else "?";
            st.w.print("  {s: <14} slot -> resolved, in {s}\n", .{ name, where }) catch {};
        }
    }
    return 1; // the first object reported is the main program: that is all we want
}

fn walk(w: *std.Io.Writer, names: []const []const u8, title: []const u8) !void {
    try w.print("{s}\n", .{title});
    var st: State = .{ .w = w, .names = names };
    _ = c.dl_iterate_phdr(callback, &st);
}

pub fn main(init: std.process.Init) !void {
    var obuf: [2048]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &obuf);
    const w = &fw.interface;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const default = [_][]const u8{ "greet_version", "greet", "getpid" };
    const names: []const []const u8 = if (args.len > 1) @ptrCast(args[1..]) else &default;
    try walk(w, names, "jump slots at the start of main:");
    try w.print("calling greet_version(): {d}\n", .{greet_version()});
    try walk(w, names, "after the first call:");
    var buf: [64]u8 = undefined;
    const cfg: Config = .{ .verbosity = 1 };
    const n = greet(&cfg, &buf, buf.len, "slots");
    try w.print("calling greet(): {s}\n", .{buf[0..n]});
    try walk(w, names, "after the second call:");
    try w.flush();
}
