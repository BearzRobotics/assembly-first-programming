//! zc: the Tiny compiler. `zc [--tokens | --ast | --ir] [-O] FILE.tl` writes the result to standard output.
//! Without a dump flag it writes x86-64 assembly for llvm-mc; `zcc.sh` runs the whole toolchain.
const std = @import("std");
const front = @import("front.zig");
const ir = @import("ir.zig");
const x64 = @import("x64.zig");

const Mode = enum { asm_out, tokens, ast, ir };

pub fn main(init: std.process.Init) !void {
    const gpa = init.arena.allocator();
    const io = init.io;
    var mode: Mode = .asm_out;
    var optimize = false;
    var path: ?[]const u8 = null;
    var args = init.minimal.args.iterate();
    _ = args.next();
    while (args.next()) |a| {
        if (std.mem.eql(u8, a, "--tokens")) mode = .tokens
        else if (std.mem.eql(u8, a, "--ast")) mode = .ast
        else if (std.mem.eql(u8, a, "--ir")) mode = .ir
        else if (std.mem.eql(u8, a, "-O")) optimize = true
        else path = a;
    }
    var ebuf: [256]u8 = undefined;
    var ew = std.Io.File.stderr().writer(io, &ebuf);
    const file = path orelse {
        try ew.interface.writeAll("usage: zc [--tokens | --ast | --ir] [-O] FILE.tl\n");
        try ew.interface.flush();
        std.process.exit(2);
    };
    const src = std.Io.Dir.cwd().readFileAlloc(io, file, gpa, .limited(1 << 20)) catch |e| {
        try ew.interface.print("zc: cannot read {s}: {s}\n", .{ file, @errorName(e) });
        try ew.interface.flush();
        std.process.exit(1);
    };

    var diag: front.Diag = .{};
    var out: std.ArrayList(u8) = .empty;
    compile(gpa, src, mode, optimize, &out, &diag) catch |e| {
        try ew.interface.print("zc: {s}: {s}\n", .{ file, if (diag.msg.len > 0) diag.msg else @errorName(e) });
        try ew.interface.flush();
        std.process.exit(1);
    };
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    try ow.interface.writeAll(out.items);
    try ow.interface.flush();
}

fn compile(gpa: std.mem.Allocator, src: []const u8, mode: Mode, optimize: bool, out: *std.ArrayList(u8), diag: *front.Diag) !void {
    const toks = try front.lex(gpa, src, diag);
    if (mode == .tokens) return front.dumpTokens(toks, out, gpa);
    const prog = try front.parse(gpa, toks, diag);
    try front.check(gpa, prog, diag);
    if (mode == .ast) return front.dumpProgram(prog, out, gpa);
    var m = try ir.lower(gpa, prog);
    if (optimize) ir.optimizeModule(&m);
    if (mode == .ir) return ir.dumpModule(m, out, gpa);
    try x64.emit(m, out, gpa);
}

test "the whole front end on a small program" {
    const gpa = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    var diag: front.Diag = .{};
    var out: std.ArrayList(u8) = .empty;
    try compile(a, "fn f(x) { return x * 2; } print(f(21));", .ir, true, &out, &diag);
    try std.testing.expect(std.mem.indexOf(u8, out.items, "call f 1") != null);
}
