//! The front end of zc, the Tiny compiler: lexer, parser, checker. Zig 0.17.1.
//! Tiny has 64-bit integers, `fn`, `let`, assignment, `if`/`else`, `while`, `return`, `print(e);` and the usual operators.
const std = @import("std");
const Allocator = std.mem.Allocator;

// ---------------------------------------------------------------- tokens

pub const Tag = enum {
    int, ident, kw_fn, kw_let, kw_if, kw_else, kw_while, kw_return, kw_print,
    lparen, rparen, lbrace, rbrace, comma, semi, assign,
    plus, minus, star, slash, percent, lt, le, gt, ge, eq, ne, andand, oror, bang, eof,
};

pub const Token = struct { tag: Tag, text: []const u8, line: u32 };

pub const LexError = error{ BadCharacter, IntegerTooLarge, OutOfMemory };

pub fn lex(gpa: Allocator, src: []const u8, diag: *Diag) LexError![]Token {
    var out: std.ArrayList(Token) = .empty;
    var i: usize = 0;
    var line: u32 = 1;
    while (i < src.len) {
        const c = src[i];
        if (c == '\n') {
            line += 1;
            i += 1;
        } else if (c == ' ' or c == '\t' or c == '\r') {
            i += 1;
        } else if (c == '/' and i + 1 < src.len and src[i + 1] == '/') {
            while (i < src.len and src[i] != '\n') i += 1;
        } else if (std.ascii.isDigit(c)) {
            const s = i;
            while (i < src.len and std.ascii.isDigit(src[i])) i += 1;
            _ = std.fmt.parseInt(i64, src[s..i], 10) catch return diag.fail(error.IntegerTooLarge, line, "integer {s} does not fit in 64 bits", .{src[s..i]});
            try out.append(gpa, .{ .tag = .int, .text = src[s..i], .line = line });
        } else if (std.ascii.isAlphabetic(c) or c == '_') {
            const s = i;
            while (i < src.len and (std.ascii.isAlphanumeric(src[i]) or src[i] == '_')) i += 1;
            const word = src[s..i];
            const kw = std.StaticStringMap(Tag).initComptime(.{
                .{ "fn", .kw_fn }, .{ "let", .kw_let }, .{ "if", .kw_if }, .{ "else", .kw_else },
                .{ "while", .kw_while }, .{ "return", .kw_return }, .{ "print", .kw_print },
            });
            try out.append(gpa, .{ .tag = kw.get(word) orelse .ident, .text = word, .line = line });
        } else {
            const two: ?Tag = if (i + 1 < src.len) switch (c) {
                '<' => if (src[i + 1] == '=') Tag.le else null,
                '>' => if (src[i + 1] == '=') Tag.ge else null,
                '=' => if (src[i + 1] == '=') Tag.eq else null,
                '!' => if (src[i + 1] == '=') Tag.ne else null,
                '&' => if (src[i + 1] == '&') Tag.andand else null,
                '|' => if (src[i + 1] == '|') Tag.oror else null,
                else => null,
            } else null;
            if (two) |t| {
                try out.append(gpa, .{ .tag = t, .text = src[i .. i + 2], .line = line });
                i += 2;
                continue;
            }
            const one: Tag = switch (c) {
                '(' => .lparen, ')' => .rparen, '{' => .lbrace, '}' => .rbrace, ',' => .comma, ';' => .semi,
                '=' => .assign, '+' => .plus, '-' => .minus, '*' => .star, '/' => .slash, '%' => .percent,
                '<' => .lt, '>' => .gt, '!' => .bang,
                else => return diag.fail(error.BadCharacter, line, "unexpected character '{c}'", .{c}),
            };
            try out.append(gpa, .{ .tag = one, .text = src[i .. i + 1], .line = line });
            i += 1;
        }
    }
    try out.append(gpa, .{ .tag = .eof, .text = "", .line = line });
    return out.toOwnedSlice(gpa);
}

/// Where the error message goes (the first error wins).
pub const Diag = struct {
    buf: [200]u8 = undefined,
    msg: []const u8 = "",
    pub fn fail(d: *Diag, err: anytype, line: u32, comptime fmt: []const u8, args: anytype) @TypeOf(err) {
        if (d.msg.len == 0) {
            const head = std.fmt.bufPrint(&d.buf, "line {d}: ", .{line}) catch "";
            const tail = std.fmt.bufPrint(d.buf[head.len..], fmt, args) catch "";
            d.msg = d.buf[0 .. head.len + tail.len];
        }
        return err;
    }
};

// ---------------------------------------------------------------- the tree

pub const BinOp = enum { add, sub, mul, div, mod, lt, le, gt, ge, eq, ne };

pub const Expr = union(enum) {
    int: i64,
    name: struct { name: []const u8, line: u32 },
    neg: *Expr,
    not: *Expr,
    bin: struct { op: BinOp, l: *Expr, r: *Expr },
    @"and": struct { l: *Expr, r: *Expr },
    @"or": struct { l: *Expr, r: *Expr },
    call: struct { name: []const u8, args: []*Expr, line: u32 },
};

pub const Stmt = union(enum) {
    let: struct { name: []const u8, value: *Expr, line: u32 },
    assign: struct { name: []const u8, value: *Expr, line: u32 },
    print: *Expr,
    expr: *Expr,
    @"if": struct { cond: *Expr, then: []Stmt, els: []Stmt },
    @"while": struct { cond: *Expr, body: []Stmt },
    ret: *Expr,
};

pub const Func = struct { name: []const u8, params: [][]const u8, body: []Stmt, line: u32 };
pub const Program = struct { funcs: []Func, main: []Stmt };

pub const ParseError = LexError || error{ Syntax };

const Parser = struct {
    gpa: Allocator,
    toks: []const Token,
    pos: usize = 0,
    diag: *Diag,

    fn peek(p: *Parser) Token {
        return p.toks[p.pos];
    }
    fn next(p: *Parser) Token {
        const t = p.toks[p.pos];
        if (t.tag != .eof) p.pos += 1;
        return t;
    }
    fn expect(p: *Parser, tag: Tag, what: []const u8) ParseError!Token {
        const t = p.peek();
        if (t.tag != tag) return p.diag.fail(error.Syntax, t.line, "expected {s}, found '{s}'", .{ what, if (t.tag == .eof) "end of file" else t.text });
        return p.next();
    }
    fn make(p: *Parser, e: Expr) ParseError!*Expr {
        const n = try p.gpa.create(Expr);
        n.* = e;
        return n;
    }

    // precedence, loosest first:  ||   &&   == !=   < <= > >=   + -   * / %   unary - !
    fn expr(p: *Parser) ParseError!*Expr {
        var l = try p.andExpr();
        while (p.peek().tag == .oror) {
            _ = p.next();
            l = try p.make(.{ .@"or" = .{ .l = l, .r = try p.andExpr() } });
        }
        return l;
    }
    fn andExpr(p: *Parser) ParseError!*Expr {
        var l = try p.equality();
        while (p.peek().tag == .andand) {
            _ = p.next();
            l = try p.make(.{ .@"and" = .{ .l = l, .r = try p.equality() } });
        }
        return l;
    }
    fn equality(p: *Parser) ParseError!*Expr {
        var l = try p.relation();
        while (true) {
            const op: BinOp = switch (p.peek().tag) { .eq => .eq, .ne => .ne, else => return l };
            _ = p.next();
            l = try p.make(.{ .bin = .{ .op = op, .l = l, .r = try p.relation() } });
        }
    }
    fn relation(p: *Parser) ParseError!*Expr {
        var l = try p.additive();
        while (true) {
            const op: BinOp = switch (p.peek().tag) { .lt => .lt, .le => .le, .gt => .gt, .ge => .ge, else => return l };
            _ = p.next();
            l = try p.make(.{ .bin = .{ .op = op, .l = l, .r = try p.additive() } });
        }
    }
    fn additive(p: *Parser) ParseError!*Expr {
        var l = try p.term();
        while (true) {
            const op: BinOp = switch (p.peek().tag) { .plus => .add, .minus => .sub, else => return l };
            _ = p.next();
            l = try p.make(.{ .bin = .{ .op = op, .l = l, .r = try p.term() } });
        }
    }
    fn term(p: *Parser) ParseError!*Expr {
        var l = try p.unary();
        while (true) {
            const op: BinOp = switch (p.peek().tag) { .star => .mul, .slash => .div, .percent => .mod, else => return l };
            _ = p.next();
            l = try p.make(.{ .bin = .{ .op = op, .l = l, .r = try p.unary() } });
        }
    }
    fn unary(p: *Parser) ParseError!*Expr {
        switch (p.peek().tag) {
            .minus => {
                _ = p.next();
                return p.make(.{ .neg = try p.unary() });
            },
            .bang => {
                _ = p.next();
                return p.make(.{ .not = try p.unary() });
            },
            else => return p.primary(),
        }
    }
    fn primary(p: *Parser) ParseError!*Expr {
        const t = p.next();
        switch (t.tag) {
            .int => return p.make(.{ .int = std.fmt.parseInt(i64, t.text, 10) catch unreachable }),
            .lparen => {
                const e = try p.expr();
                _ = try p.expect(.rparen, "')'");
                return e;
            },
            .ident => {
                if (p.peek().tag != .lparen) return p.make(.{ .name = .{ .name = t.text, .line = t.line } });
                _ = p.next();
                var args: std.ArrayList(*Expr) = .empty;
                if (p.peek().tag != .rparen) {
                    while (true) {
                        try args.append(p.gpa, try p.expr());
                        if (p.peek().tag != .comma) break;
                        _ = p.next();
                    }
                }
                _ = try p.expect(.rparen, "')'");
                return p.make(.{ .call = .{ .name = t.text, .args = try args.toOwnedSlice(p.gpa), .line = t.line } });
            },
            else => return p.diag.fail(error.Syntax, t.line, "expected an expression, found '{s}'", .{if (t.tag == .eof) "end of file" else t.text}),
        }
    }

    fn block(p: *Parser) ParseError![]Stmt {
        _ = try p.expect(.lbrace, "'{'");
        var list: std.ArrayList(Stmt) = .empty;
        while (p.peek().tag != .rbrace) {
            if (p.peek().tag == .eof) return p.diag.fail(error.Syntax, p.peek().line, "expected '}}', found end of file", .{});
            try list.append(p.gpa, try p.stmt());
        }
        _ = p.next();
        return list.toOwnedSlice(p.gpa);
    }

    fn stmt(p: *Parser) ParseError!Stmt {
        const t = p.peek();
        switch (t.tag) {
            .kw_let => {
                _ = p.next();
                const name = try p.expect(.ident, "a name");
                _ = try p.expect(.assign, "'='");
                const v = try p.expr();
                _ = try p.expect(.semi, "';'");
                return .{ .let = .{ .name = name.text, .value = v, .line = t.line } };
            },
            .kw_print => {
                _ = p.next();
                _ = try p.expect(.lparen, "'('");
                const v = try p.expr();
                _ = try p.expect(.rparen, "')'");
                _ = try p.expect(.semi, "';'");
                return .{ .print = v };
            },
            .kw_return => {
                _ = p.next();
                const v = try p.expr();
                _ = try p.expect(.semi, "';'");
                return .{ .ret = v };
            },
            .kw_if => {
                _ = p.next();
                _ = try p.expect(.lparen, "'('");
                const c = try p.expr();
                _ = try p.expect(.rparen, "')'");
                const then = try p.block();
                var els: []Stmt = &.{};
                if (p.peek().tag == .kw_else) {
                    _ = p.next();
                    els = if (p.peek().tag == .kw_if) blk: {
                        const one = try p.gpa.alloc(Stmt, 1);
                        one[0] = try p.stmt();
                        break :blk one;
                    } else try p.block();
                }
                return .{ .@"if" = .{ .cond = c, .then = then, .els = els } };
            },
            .kw_while => {
                _ = p.next();
                _ = try p.expect(.lparen, "'('");
                const c = try p.expr();
                _ = try p.expect(.rparen, "')'");
                return .{ .@"while" = .{ .cond = c, .body = try p.block() } };
            },
            .ident => {
                if (p.toks[p.pos + 1].tag == .assign) {
                    _ = p.next();
                    _ = p.next();
                    const v = try p.expr();
                    _ = try p.expect(.semi, "';'");
                    return .{ .assign = .{ .name = t.text, .value = v, .line = t.line } };
                }
                const e = try p.expr();
                _ = try p.expect(.semi, "';'");
                return .{ .expr = e };
            },
            else => {
                const e = try p.expr();
                _ = try p.expect(.semi, "';'");
                return .{ .expr = e };
            },
        }
    }

    fn func(p: *Parser) ParseError!Func {
        const kw = try p.expect(.kw_fn, "'fn'");
        const name = try p.expect(.ident, "a function name");
        _ = try p.expect(.lparen, "'('");
        var params: std.ArrayList([]const u8) = .empty;
        if (p.peek().tag != .rparen) {
            while (true) {
                try params.append(p.gpa, (try p.expect(.ident, "a parameter name")).text);
                if (p.peek().tag != .comma) break;
                _ = p.next();
            }
        }
        _ = try p.expect(.rparen, "')'");
        return .{ .name = name.text, .params = try params.toOwnedSlice(p.gpa), .body = try p.block(), .line = kw.line };
    }
};

pub fn parse(gpa: Allocator, toks: []const Token, diag: *Diag) ParseError!Program {
    var p = Parser{ .gpa = gpa, .toks = toks, .diag = diag };
    var funcs: std.ArrayList(Func) = .empty;
    var main: std.ArrayList(Stmt) = .empty;
    while (p.peek().tag != .eof) {
        if (p.peek().tag == .kw_fn) try funcs.append(gpa, try p.func()) else try main.append(gpa, try p.stmt());
    }
    return .{ .funcs = try funcs.toOwnedSlice(gpa), .main = try main.toOwnedSlice(gpa) };
}

// ---------------------------------------------------------------- the checker

pub const CheckError = error{ Undefined, Redefined, Arity, TooManyParams, OutOfMemory };
pub const max_params = 6;

pub fn check(gpa: Allocator, prog: Program, diag: *Diag) CheckError!void {
    var arity: std.StringHashMapUnmanaged(usize) = .empty;
    for (prog.funcs) |f| {
        if (arity.contains(f.name)) return diag.fail(error.Redefined, f.line, "function '{s}' is defined twice", .{f.name});
        if (f.params.len > max_params) return diag.fail(error.TooManyParams, f.line, "function '{s}' has {d} parameters; the limit is {d} (the registers)", .{ f.name, f.params.len, max_params });
        try arity.put(gpa, f.name, f.params.len);
    }
    for (prog.funcs) |f| {
        var vars: std.StringHashMapUnmanaged(void) = .empty;
        for (f.params) |pn| {
            if (vars.contains(pn)) return diag.fail(error.Redefined, f.line, "parameter '{s}' is repeated", .{pn});
            try vars.put(gpa, pn, {});
        }
        try checkBlock(gpa, f.body, &vars, &arity, diag);
    }
    var vars: std.StringHashMapUnmanaged(void) = .empty;
    try checkBlock(gpa, prog.main, &vars, &arity, diag);
}

fn checkBlock(gpa: Allocator, stmts: []const Stmt, vars: *std.StringHashMapUnmanaged(void), arity: *const std.StringHashMapUnmanaged(usize), diag: *Diag) CheckError!void {
    for (stmts) |s| switch (s) {
        .let => |l| {
            try checkExpr(l.value, vars, arity, diag);
            try vars.put(gpa, l.name, {});
        },
        .assign => |a| {
            if (!vars.contains(a.name)) return diag.fail(error.Undefined, a.line, "'{s}' is assigned but was never declared with let", .{a.name});
            try checkExpr(a.value, vars, arity, diag);
        },
        .print => |e| try checkExpr(e, vars, arity, diag),
        .expr => |e| try checkExpr(e, vars, arity, diag),
        .ret => |e| try checkExpr(e, vars, arity, diag),
        .@"if" => |i| {
            try checkExpr(i.cond, vars, arity, diag);
            try checkBlock(gpa, i.then, vars, arity, diag);
            try checkBlock(gpa, i.els, vars, arity, diag);
        },
        .@"while" => |w| {
            try checkExpr(w.cond, vars, arity, diag);
            try checkBlock(gpa, w.body, vars, arity, diag);
        },
    };
}

fn checkExpr(e: *const Expr, vars: *const std.StringHashMapUnmanaged(void), arity: *const std.StringHashMapUnmanaged(usize), diag: *Diag) CheckError!void {
    switch (e.*) {
        .int => {},
        .name => |n| if (!vars.contains(n.name)) return diag.fail(error.Undefined, n.line, "'{s}' is not defined here", .{n.name}),
        .neg, .not => |x| try checkExpr(x, vars, arity, diag),
        .bin => |b| {
            try checkExpr(b.l, vars, arity, diag);
            try checkExpr(b.r, vars, arity, diag);
        },
        .@"and" => |b| {
            try checkExpr(b.l, vars, arity, diag);
            try checkExpr(b.r, vars, arity, diag);
        },
        .@"or" => |b| {
            try checkExpr(b.l, vars, arity, diag);
            try checkExpr(b.r, vars, arity, diag);
        },
        .call => |c| {
            const want = arity.get(c.name) orelse return diag.fail(error.Undefined, c.line, "function '{s}' is not defined", .{c.name});
            if (want != c.args.len) return diag.fail(error.Arity, c.line, "'{s}' takes {d} argument(s), not {d}", .{ c.name, want, c.args.len });
            for (c.args) |a| try checkExpr(a, vars, arity, diag);
        },
    }
}

// ---------------------------------------------------------------- printing

pub fn dumpTokens(toks: []const Token, out: *std.ArrayList(u8), gpa: Allocator) !void {
    for (toks) |t| try out.print(gpa, "{d}: {s} '{s}'\n", .{ t.line, @tagName(t.tag), t.text });
}

pub fn dumpExpr(e: *const Expr, out: *std.ArrayList(u8), gpa: Allocator) error{OutOfMemory}!void {
    switch (e.*) {
        .int => |v| try out.print(gpa, "{d}", .{v}),
        .name => |n| try out.appendSlice(gpa, n.name),
        .neg => |x| {
            try out.appendSlice(gpa, "(neg ");
            try dumpExpr(x, out, gpa);
            try out.append(gpa, ')');
        },
        .not => |x| {
            try out.appendSlice(gpa, "(not ");
            try dumpExpr(x, out, gpa);
            try out.append(gpa, ')');
        },
        .bin => |b| {
            try out.print(gpa, "({s} ", .{@tagName(b.op)});
            try dumpExpr(b.l, out, gpa);
            try out.append(gpa, ' ');
            try dumpExpr(b.r, out, gpa);
            try out.append(gpa, ')');
        },
        .@"and" => |b| {
            try out.appendSlice(gpa, "(and ");
            try dumpExpr(b.l, out, gpa);
            try out.append(gpa, ' ');
            try dumpExpr(b.r, out, gpa);
            try out.append(gpa, ')');
        },
        .@"or" => |b| {
            try out.appendSlice(gpa, "(or ");
            try dumpExpr(b.l, out, gpa);
            try out.append(gpa, ' ');
            try dumpExpr(b.r, out, gpa);
            try out.append(gpa, ')');
        },
        .call => |c| {
            try out.print(gpa, "(call {s}", .{c.name});
            for (c.args) |a| {
                try out.append(gpa, ' ');
                try dumpExpr(a, out, gpa);
            }
            try out.append(gpa, ')');
        },
    }
}

fn dumpStmts(stmts: []const Stmt, depth: usize, out: *std.ArrayList(u8), gpa: Allocator) error{OutOfMemory}!void {
    for (stmts) |s| {
        try out.appendNTimes(gpa, ' ', depth * 2);
        switch (s) {
            .let => |l| {
                try out.print(gpa, "let {s} = ", .{l.name});
                try dumpExpr(l.value, out, gpa);
                try out.append(gpa, '\n');
            },
            .assign => |a| {
                try out.print(gpa, "set {s} = ", .{a.name});
                try dumpExpr(a.value, out, gpa);
                try out.append(gpa, '\n');
            },
            .print => |e| {
                try out.appendSlice(gpa, "print ");
                try dumpExpr(e, out, gpa);
                try out.append(gpa, '\n');
            },
            .expr => |e| {
                try out.appendSlice(gpa, "do ");
                try dumpExpr(e, out, gpa);
                try out.append(gpa, '\n');
            },
            .ret => |e| {
                try out.appendSlice(gpa, "return ");
                try dumpExpr(e, out, gpa);
                try out.append(gpa, '\n');
            },
            .@"if" => |i| {
                try out.appendSlice(gpa, "if ");
                try dumpExpr(i.cond, out, gpa);
                try out.append(gpa, '\n');
                try dumpStmts(i.then, depth + 1, out, gpa);
                if (i.els.len > 0) {
                    try out.appendNTimes(gpa, ' ', depth * 2);
                    try out.appendSlice(gpa, "else\n");
                    try dumpStmts(i.els, depth + 1, out, gpa);
                }
            },
            .@"while" => |w| {
                try out.appendSlice(gpa, "while ");
                try dumpExpr(w.cond, out, gpa);
                try out.append(gpa, '\n');
                try dumpStmts(w.body, depth + 1, out, gpa);
            },
        }
    }
}

pub fn dumpProgram(prog: Program, out: *std.ArrayList(u8), gpa: Allocator) !void {
    for (prog.funcs) |f| {
        try out.print(gpa, "fn {s}(", .{f.name});
        for (f.params, 0..) |pn, i| try out.print(gpa, "{s}{s}", .{ if (i > 0) ", " else "", pn });
        try out.appendSlice(gpa, ")\n");
        try dumpStmts(f.body, 1, out, gpa);
    }
    try out.appendSlice(gpa, "main\n");
    try dumpStmts(prog.main, 1, out, gpa);
}
