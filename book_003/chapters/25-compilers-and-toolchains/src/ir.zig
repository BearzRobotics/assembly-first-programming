//! The middle of zc: a stack-machine IR, the lowering from the tree, and a small optimizer. Zig 0.17.1.
const std = @import("std");
const Allocator = std.mem.Allocator;
const front = @import("front.zig");

pub const BinOp = front.BinOp;

pub const Inst = union(enum) {
    push: i64, // push a constant
    load: u32, // push local slot n
    store: u32, // pop into local slot n
    bin: BinOp, // pop r, pop l, push l op r
    neg,
    not,
    call: struct { name: []const u8, argc: u8 }, // pops argc arguments (last on top), pushes the result
    drop, // pop and discard
    print, // pop and print
    ret, // pop the result and return
    label: u32,
    jmp: u32,
    jz: u32, // pop; jump if zero
    jnz: u32, // pop; jump if not zero
};

pub const Function = struct { name: []const u8, nparams: u32, nslots: u32, code: []Inst };
pub const Module = struct { funcs: []Function, main: Function };

const Lower = struct {
    gpa: Allocator,
    code: std.ArrayList(Inst) = .empty,
    slots: std.StringHashMapUnmanaged(u32) = .empty,
    next_label: u32 = 0,

    fn slot(l: *Lower, name: []const u8) !u32 {
        const g = try l.slots.getOrPut(l.gpa, name);
        if (!g.found_existing) g.value_ptr.* = @intCast(l.slots.count() - 1);
        return g.value_ptr.*;
    }
    fn label(l: *Lower) u32 {
        l.next_label += 1;
        return l.next_label - 1;
    }
    fn emit(l: *Lower, i: Inst) !void {
        try l.code.append(l.gpa, i);
    }

    fn expr(l: *Lower, e: *const front.Expr) error{OutOfMemory}!void {
        switch (e.*) {
            .int => |v| try l.emit(.{ .push = v }),
            .name => |n| try l.emit(.{ .load = try l.slot(n.name) }),
            .neg => |x| {
                try l.expr(x);
                try l.emit(.neg);
            },
            .not => |x| {
                try l.expr(x);
                try l.emit(.not);
            },
            .bin => |b| {
                try l.expr(b.l);
                try l.expr(b.r);
                try l.emit(.{ .bin = b.op });
            },
            .@"and" => |b| { // l && r: 0 if l is 0, else (r != 0)
                const lf = l.label();
                const le = l.label();
                try l.expr(b.l);
                try l.emit(.{ .jz = lf });
                try l.expr(b.r);
                try l.emit(.{ .jz = lf });
                try l.emit(.{ .push = 1 });
                try l.emit(.{ .jmp = le });
                try l.emit(.{ .label = lf });
                try l.emit(.{ .push = 0 });
                try l.emit(.{ .label = le });
            },
            .@"or" => |b| {
                const lt = l.label();
                const le = l.label();
                try l.expr(b.l);
                try l.emit(.{ .jnz = lt });
                try l.expr(b.r);
                try l.emit(.{ .jnz = lt });
                try l.emit(.{ .push = 0 });
                try l.emit(.{ .jmp = le });
                try l.emit(.{ .label = lt });
                try l.emit(.{ .push = 1 });
                try l.emit(.{ .label = le });
            },
            .call => |c| {
                for (c.args) |a| try l.expr(a);
                try l.emit(.{ .call = .{ .name = c.name, .argc = @intCast(c.args.len) } });
            },
        }
    }

    fn stmts(l: *Lower, list: []const front.Stmt) error{OutOfMemory}!void {
        for (list) |s| switch (s) {
            .let => |x| {
                try l.expr(x.value);
                try l.emit(.{ .store = try l.slot(x.name) });
            },
            .assign => |x| {
                try l.expr(x.value);
                try l.emit(.{ .store = try l.slot(x.name) });
            },
            .print => |e| {
                try l.expr(e);
                try l.emit(.print);
            },
            .expr => |e| {
                try l.expr(e);
                try l.emit(.drop);
            },
            .ret => |e| {
                try l.expr(e);
                try l.emit(.ret);
            },
            .@"if" => |i| {
                const lelse = l.label();
                const lend = l.label();
                try l.expr(i.cond);
                try l.emit(.{ .jz = lelse });
                try l.stmts(i.then);
                if (i.els.len > 0) try l.emit(.{ .jmp = lend });
                try l.emit(.{ .label = lelse });
                if (i.els.len > 0) {
                    try l.stmts(i.els);
                    try l.emit(.{ .label = lend });
                }
            },
            .@"while" => |w| {
                const ltop = l.label();
                const lend = l.label();
                try l.emit(.{ .label = ltop });
                try l.expr(w.cond);
                try l.emit(.{ .jz = lend });
                try l.stmts(w.body);
                try l.emit(.{ .jmp = ltop });
                try l.emit(.{ .label = lend });
            },
        };
    }
};

fn lowerFunc(gpa: Allocator, name: []const u8, params: []const []const u8, body: []const front.Stmt) !Function {
    var l = Lower{ .gpa = gpa };
    for (params) |p| _ = try l.slot(p); // parameters are the first slots
    try l.stmts(body);
    try l.emit(.{ .push = 0 }); // falling off the end returns 0
    try l.emit(.ret);
    return .{ .name = name, .nparams = @intCast(params.len), .nslots = @intCast(l.slots.count()), .code = try l.code.toOwnedSlice(gpa) };
}

pub fn lower(gpa: Allocator, prog: front.Program) !Module {
    const funcs = try gpa.alloc(Function, prog.funcs.len);
    for (prog.funcs, 0..) |f, i| funcs[i] = try lowerFunc(gpa, f.name, f.params, f.body);
    return .{ .funcs = funcs, .main = try lowerFunc(gpa, "main", &.{}, prog.main) };
}

// ---------------------------------------------------------------- the optimizer

pub fn evalBin(op: BinOp, a: i64, b: i64) ?i64 {
    return switch (op) {
        .add => a +% b,
        .sub => a -% b,
        .mul => a *% b,
        .div => if (b == 0 or (a == std.math.minInt(i64) and b == -1)) null else @divTrunc(a, b),
        .mod => if (b == 0 or (a == std.math.minInt(i64) and b == -1)) null else @rem(a, b),
        .lt => @intFromBool(a < b),
        .le => @intFromBool(a <= b),
        .gt => @intFromBool(a > b),
        .ge => @intFromBool(a >= b),
        .eq => @intFromBool(a == b),
        .ne => @intFromBool(a != b),
    };
}

/// One pass of peephole rules over a function; returns the new length (the code is rewritten in place).
fn pass(code: []Inst) usize {
    var out: usize = 0;
    var i: usize = 0;
    while (i < code.len) {
        // push a; push b; bin op  ->  push (a op b)       (constant folding; division by zero is left to run time)
        if (i + 2 < code.len and code[i] == .push and code[i + 1] == .push and code[i + 2] == .bin) {
            if (evalBin(code[i + 2].bin, code[i].push, code[i + 1].push)) |v| {
                code[out] = .{ .push = v };
                out += 1;
                i += 3;
                continue;
            }
        }
        if (i + 1 < code.len and code[i] == .push) {
            const v = code[i].push;
            switch (code[i + 1]) {
                .neg => { // push a; neg  ->  push -a
                    code[out] = .{ .push = 0 -% v };
                    out += 1;
                    i += 2;
                    continue;
                },
                .not => {
                    code[out] = .{ .push = @intFromBool(v == 0) };
                    out += 1;
                    i += 2;
                    continue;
                },
                .drop => { // push a; drop  ->  nothing
                    i += 2;
                    continue;
                },
                .jz => |t| { // push a; jz L  ->  jmp L  or  nothing
                    if (v == 0) {
                        code[out] = .{ .jmp = t };
                        out += 1;
                    }
                    i += 2;
                    continue;
                },
                .jnz => |t| {
                    if (v != 0) {
                        code[out] = .{ .jmp = t };
                        out += 1;
                    }
                    i += 2;
                    continue;
                },
                else => {},
            }
        }
        // jmp L; label L  ->  label L
        if (i + 1 < code.len and code[i] == .jmp and code[i + 1] == .label and code[i].jmp == code[i + 1].label) {
            i += 1;
            continue;
        }
        code[out] = code[i];
        out += 1;
        i += 1;
    }
    return out;
}

/// Remove code that follows an unconditional `jmp` or `ret` up to the next label.
fn unreachable_code(code: []Inst) usize {
    var out: usize = 0;
    var dead = false;
    for (code) |ins| {
        if (ins == .label) dead = false;
        if (dead) continue;
        code[out] = ins;
        out += 1;
        if (ins == .jmp or ins == .ret) dead = true;
    }
    return out;
}

pub fn optimize(f: *Function) void {
    var n = f.code.len;
    while (true) {
        const a = pass(f.code[0..n]);
        const b = unreachable_code(f.code[0..a]);
        if (b == n) break;
        n = b;
    }
    f.code = f.code[0..n];
}

pub fn optimizeModule(m: *Module) void {
    for (m.funcs) |*f| optimize(f);
    optimize(&m.main);
}

// ---------------------------------------------------------------- printing

pub fn dumpFunc(f: Function, out: *std.ArrayList(u8), gpa: Allocator) !void {
    try out.print(gpa, "func {s} params={d} slots={d}\n", .{ f.name, f.nparams, f.nslots });
    for (f.code) |ins| switch (ins) {
        .push => |v| try out.print(gpa, "  push {d}\n", .{v}),
        .load => |n| try out.print(gpa, "  load {d}\n", .{n}),
        .store => |n| try out.print(gpa, "  store {d}\n", .{n}),
        .bin => |op| try out.print(gpa, "  {s}\n", .{@tagName(op)}),
        .call => |c| try out.print(gpa, "  call {s} {d}\n", .{ c.name, c.argc }),
        .label => |n| try out.print(gpa, "L{d}:\n", .{n}),
        .jmp => |n| try out.print(gpa, "  jmp L{d}\n", .{n}),
        .jz => |n| try out.print(gpa, "  jz L{d}\n", .{n}),
        .jnz => |n| try out.print(gpa, "  jnz L{d}\n", .{n}),
        else => try out.print(gpa, "  {s}\n", .{@tagName(ins)}),
    };
}

pub fn dumpModule(m: Module, out: *std.ArrayList(u8), gpa: Allocator) !void {
    for (m.funcs) |f| try dumpFunc(f, out, gpa);
    try dumpFunc(m.main, out, gpa);
}
