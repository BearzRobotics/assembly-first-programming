//! vm: a tiny stack machine with cons cells and a mark-and-sweep garbage collector (Chapter 24, section 24.7).
//! The language ("mu") has integers and pairs.  The heap is a linked list of every pair that was ever allocated; the collector
//! finds the live ones from the roots (the operand stack and the local slots) and frees the rest.
const std = @import("std");
const Allocator = std.mem.Allocator;

pub const Op = enum { push, cons, car, cdr, add, sub, dup, drop, swap, isobj, load, store, jmp, jmpz, print, gc, halt };

pub const Instr = struct { op: Op, arg: i64 = 0 };

pub const Obj = struct {
    next: ?*Obj, // the list of all objects: how the sweep finds them
    marked: bool = false,
    dead: bool = false, // only with keep_dead: a collected object that is kept so that a later use can be DETECTED
    car: Value,
    cdr: Value,
};

pub const Value = union(enum) { int: i64, obj: *Obj };

/// Deliberately broken collectors, for the tests of section 24.8: they must be caught.
pub const Bug = enum { none, skip_locals, pop_early };

pub const Error = error{ StackUnderflow, StackOverflow, TypeError, UseAfterCollect, BadJump, StepLimit, OutOfMemory };

pub const Stats = struct { collections: usize = 0, allocated: usize = 0, freed: usize = 0, peak_live: usize = 0 };

pub const Options = struct {
    /// Collect when this many objects are live (the threshold then becomes twice the number that survived, but never less than this).
    min_threshold: usize = 1024,
    keep_dead: bool = false,
    bug: Bug = .none,
    step_limit: usize = 10_000_000,
};

pub const Vm = struct {
    gpa: Allocator,
    opts: Options,
    stack: [256]Value = undefined,
    sp: usize = 0,
    locals: [16]Value = @splat(.{ .int = 0 }),
    objects: ?*Obj = null,
    live: usize = 0,
    threshold: usize,
    graveyard: std.ArrayList(*Obj) = .empty,
    gray: std.ArrayList(*Obj) = .empty,
    out: std.ArrayList(u8) = .empty,
    stats: Stats = .{},

    pub fn init(gpa: Allocator, opts: Options) Vm {
        return .{ .gpa = gpa, .opts = opts, .threshold = opts.min_threshold };
    }

    pub fn deinit(self: *Vm) void {
        var o = self.objects;
        while (o) |p| {
            o = p.next;
            self.gpa.destroy(p);
        }
        for (self.graveyard.items) |p| self.gpa.destroy(p);
        self.graveyard.deinit(self.gpa);
        self.gray.deinit(self.gpa);
        self.out.deinit(self.gpa);
    }

    // ---- the collector -----------------------------------------------------------------------------------------------------

    fn markValue(self: *Vm, v: Value) Error!void {
        if (v == .obj) try self.gray.append(self.gpa, v.obj);
        // an explicit work list instead of recursion: a list of a million pairs must not need a million stack frames
        while (self.gray.pop()) |o| {
            if (o.dead) return error.UseAfterCollect;
            if (o.marked) continue;
            o.marked = true;
            if (o.car == .obj) try self.gray.append(self.gpa, o.car.obj);
            if (o.cdr == .obj) try self.gray.append(self.gpa, o.cdr.obj);
        }
    }

    pub fn collect(self: *Vm) Error!void {
        self.stats.collections += 1;
        // 1. mark: everything reachable from the roots
        for (self.stack[0..self.sp]) |v| try self.markValue(v);
        if (self.opts.bug != .skip_locals) {
            for (self.locals) |v| try self.markValue(v);
        }
        // 2. sweep: walk the list of all objects; free the unmarked, clear the marks of the rest
        var link: *?*Obj = &self.objects;
        while (link.*) |o| {
            if (o.marked) {
                o.marked = false;
                link = &o.next;
            } else {
                link.* = o.next;
                self.live -= 1;
                self.stats.freed += 1;
                if (self.opts.keep_dead) {
                    o.dead = true;
                    try self.graveyard.append(self.gpa, o);
                } else self.gpa.destroy(o);
            }
        }
        self.threshold = @max(self.opts.min_threshold, self.live * 2);
    }

    fn newObj(self: *Vm, car: Value, cdr: Value) Error!*Obj {
        if (self.live >= self.threshold) try self.collect();
        const o = try self.gpa.create(Obj);
        o.* = .{ .next = self.objects, .car = car, .cdr = cdr };
        self.objects = o;
        self.live += 1;
        self.stats.allocated += 1;
        self.stats.peak_live = @max(self.stats.peak_live, self.live);
        return o;
    }

    // ---- the machine ------------------------------------------------------------------------------------------------------------

    fn push(self: *Vm, v: Value) Error!void {
        if (self.sp == self.stack.len) return error.StackOverflow;
        self.stack[self.sp] = v;
        self.sp += 1;
    }

    fn pop(self: *Vm) Error!Value {
        if (self.sp == 0) return error.StackUnderflow;
        self.sp -= 1;
        return self.stack[self.sp];
    }

    fn popInt(self: *Vm) Error!i64 {
        return switch (try self.pop()) {
            .int => |n| n,
            .obj => error.TypeError,
        };
    }

    fn popObj(self: *Vm) Error!*Obj {
        const o = switch (try self.pop()) {
            .obj => |p| p,
            .int => return error.TypeError,
        };
        if (o.dead) return error.UseAfterCollect;
        return o;
    }

    fn emit(self: *Vm, n: i64) Error!void {
        var buf: [32]u8 = undefined;
        try self.out.appendSlice(self.gpa, std.fmt.bufPrint(&buf, "{d}\n", .{n}) catch unreachable);
    }

    pub fn run(self: *Vm, prog: []const Instr) Error!void {
        var pc: usize = 0;
        var steps: usize = 0;
        while (pc < prog.len) {
            steps += 1;
            if (steps > self.opts.step_limit) return error.StepLimit;
            const in = prog[pc];
            pc += 1;
            switch (in.op) {
                .push => try self.push(.{ .int = in.arg }),
                .cons => {
                    if (self.sp < 2) return error.StackUnderflow;
                    if (self.opts.bug == .pop_early) {
                        // the classic mistake: take the operands off the stack, THEN allocate. If the allocation collects, nothing
                        // reaches them any more.
                        const cdr = try self.pop();
                        const car = try self.pop();
                        const o = try self.newObj(car, cdr);
                        try self.push(.{ .obj = o });
                    } else {
                        // the operands stay on the stack (they are roots) until the new pair exists
                        const o = try self.newObj(self.stack[self.sp - 2], self.stack[self.sp - 1]);
                        self.sp -= 2;
                        try self.push(.{ .obj = o });
                    }
                },
                .car => try self.push((try self.popObj()).car),
                .cdr => try self.push((try self.popObj()).cdr),
                .add => {
                    const b = try self.popInt();
                    const a = try self.popInt();
                    try self.push(.{ .int = a +% b });
                },
                .sub => {
                    const b = try self.popInt();
                    const a = try self.popInt();
                    try self.push(.{ .int = a -% b });
                },
                .dup => {
                    const v = try self.pop();
                    try self.push(v);
                    try self.push(v);
                },
                .drop => _ = try self.pop(),
                .swap => {
                    const b = try self.pop();
                    const a = try self.pop();
                    try self.push(b);
                    try self.push(a);
                },
                .isobj => {
                    const v = try self.pop();
                    try self.push(.{ .int = @intFromBool(v == .obj) });
                },
                .load => try self.push(self.locals[@intCast(in.arg)]),
                .store => self.locals[@intCast(in.arg)] = try self.pop(),
                .jmp => pc = @intCast(in.arg),
                .jmpz => if (try self.popInt() == 0) {
                    pc = @intCast(in.arg);
                },
                .print => try self.emit(try self.popInt()),
                .gc => try self.collect(),
                .halt => return,
            }
        }
    }
};

// ---- the assembler -------------------------------------------------------------------------------------------------------

pub const ParseError = error{ Syntax, UnknownLabel, OutOfMemory };

/// One instruction per line, `name:` labels, `#` comments. Operands: an integer (push, load, store) or a label (jmp, jmpz).
pub fn parse(gpa: Allocator, text: []const u8) ParseError![]Instr {
    var labels: std.StringHashMapUnmanaged(usize) = .empty;
    defer labels.deinit(gpa);
    var prog: std.ArrayList(Instr) = .empty;
    errdefer prog.deinit(gpa);
    var pending: std.ArrayList(struct { at: usize, name: []const u8 }) = .empty;
    defer pending.deinit(gpa);

    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        var line = raw;
        if (std.mem.indexOfScalar(u8, line, '#')) |i| line = line[0..i];
        line = std.mem.trim(u8, line, " \t\r");
        if (line.len == 0) continue;
        if (line[line.len - 1] == ':') {
            try labels.put(gpa, line[0 .. line.len - 1], prog.items.len);
            continue;
        }
        var it = std.mem.tokenizeAny(u8, line, " \t");
        const name = it.next().?;
        const op = std.meta.stringToEnum(Op, name) orelse return error.Syntax;
        var in = Instr{ .op = op };
        switch (op) {
            .push, .load, .store => in.arg = std.fmt.parseInt(i64, it.next() orelse return error.Syntax, 10) catch return error.Syntax,
            .jmp, .jmpz => try pending.append(gpa, .{ .at = prog.items.len, .name = it.next() orelse return error.Syntax }),
            else => {},
        }
        if (it.next() != null) return error.Syntax;
        if ((op == .load or op == .store) and (in.arg < 0 or in.arg > 15)) return error.Syntax;
        try prog.append(gpa, in);
    }
    for (pending.items) |p| prog.items[p.at].arg = @intCast(labels.get(p.name) orelse return error.UnknownLabel);
    return prog.toOwnedSlice(gpa);
}

// ---- tests ---------------------------------------------------------------------------------------------------------------

fn runText(text: []const u8, opts: Options) !struct { out: []u8, stats: Stats } {
    const gpa = std.testing.allocator;
    const prog = try parse(gpa, text);
    defer gpa.free(prog);
    var vm = Vm.init(gpa, opts);
    defer vm.deinit();
    try vm.run(prog);
    return .{ .out = try gpa.dupe(u8, vm.out.items), .stats = vm.stats };
}

test "arithmetic and printing" {
    const r = try runText("push 2\npush 3\nadd\nprint\npush 9\npush 4\nsub\nprint\n", .{});
    defer std.testing.allocator.free(r.out);
    try std.testing.expectEqualStrings("5\n5\n", r.out);
}

test "pairs: cons, car, cdr, isobj" {
    const r = try runText("push 7\npush 8\ncons\ndup\ncar\nprint\ncdr\nprint\npush 5\nisobj\nprint\n", .{});
    defer std.testing.allocator.free(r.out);
    try std.testing.expectEqualStrings("7\n8\n0\n", r.out);
}

test "a loop counts down" {
    const r = try runText("push 3\nstore 0\ntop:\nload 0\njmpz end\nload 0\nprint\nload 0\npush 1\nsub\nstore 0\njmp top\nend:\n", .{});
    defer std.testing.allocator.free(r.out);
    try std.testing.expectEqualStrings("3\n2\n1\n", r.out);
}

const churn =
    \\ push 0
    \\ store 1
    \\ outer:
    \\ push 0
    \\ store 0
    \\ push 20
    \\ store 2
    \\ inner:
    \\ load 2
    \\ jmpz made
    \\ load 2
    \\ load 0
    \\ cons
    \\ store 0
    \\ load 2
    \\ push 1
    \\ sub
    \\ store 2
    \\ jmp inner
    \\ made:
    \\ load 1
    \\ push 1
    \\ add
    \\ store 1
    \\ load 1
    \\ push 50
    \\ sub
    \\ jmpz fin
    \\ jmp outer
    \\ fin:
    \\ load 0
    \\ car
    \\ print
;

test "garbage is collected: 1000 pairs are allocated, few survive" {
    const r = try runText(churn, .{ .min_threshold = 30 });
    defer std.testing.allocator.free(r.out);
    try std.testing.expectEqualStrings("1\n", r.out);
    try std.testing.expectEqual(@as(usize, 1000), r.stats.allocated);
    try std.testing.expect(r.stats.collections > 10);
    try std.testing.expect(r.stats.peak_live < 80);
}

test "a pair reachable only from a local survives; a dropped one does not" {
    const r = try runText("push 1\npush 2\ncons\nstore 3\ngc\nload 3\ncar\nprint\npush 5\npush 6\ncons\ndrop\ngc\n", .{ .keep_dead = true });
    defer std.testing.allocator.free(r.out);
    try std.testing.expectEqualStrings("1\n", r.out);
    try std.testing.expectEqual(@as(usize, 1), r.stats.freed);
}

// a pair that lives only in a local slot while the program allocates garbage around it
const held =
    \\ push 1
    \\ push 2
    \\ cons
    \\ store 0
    \\ push 40
    \\ store 1
    \\ loop:
    \\ load 1
    \\ jmpz done
    \\ push 7
    \\ push 8
    \\ cons
    \\ drop
    \\ load 1
    \\ push 1
    \\ sub
    \\ store 1
    \\ jmp loop
    \\ done:
    \\ load 0
    \\ car
    \\ print
;

test "the broken collectors are caught" {
    // the correct collector keeps the held pair alive
    const ok = try runText(held, .{ .min_threshold = 5, .keep_dead = true });
    defer std.testing.allocator.free(ok.out);
    try std.testing.expectEqualStrings("1\n", ok.out);
    // skip_locals: the pair in local 0 is freed although it is still in use
    try std.testing.expectError(error.UseAfterCollect, runText(held, .{ .min_threshold = 5, .keep_dead = true, .bug = .skip_locals }));
    // pop_early: the operands of cons are not roots while the new pair is allocated
    const prog = "push 1\npush 2\ncons\npush 3\ncons\npush 4\ncons\ncar\ncar\nprint\ngc\n";
    try std.testing.expectError(error.UseAfterCollect, runText(prog, .{ .min_threshold = 1, .keep_dead = true, .bug = .pop_early }));
}

test "errors" {
    try std.testing.expectError(error.StackUnderflow, runText("add\n", .{}));
    try std.testing.expectError(error.TypeError, runText("push 1\ncar\n", .{}));
    try std.testing.expectError(error.StepLimit, runText("top:\njmp top\n", .{ .step_limit = 100 }));
    try std.testing.expectError(error.Syntax, parse(std.testing.allocator, "frobnicate\n"));
    try std.testing.expectError(error.UnknownLabel, parse(std.testing.allocator, "jmp nowhere\n"));
}
