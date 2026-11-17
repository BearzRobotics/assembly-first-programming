//! The parser: tokens -> a tree. Recursive descent over this grammar (POSIX shell, the part that fits a chapter):
//!
//!   list     := and_or { (';' | '&' | NEWLINE) and_or }
//!   and_or   := pipeline { ('&&' | '||') pipeline }
//!   pipeline := ['!'] command { '|' command }
//!   command  := simple | compound { redirect }
//!   compound := '{' list '}' | '(' list ')' | if | while | until | for
//!   simple   := { NAME=word | redirect } { word | redirect }
//!   redirect := [n] ('<' | '>' | '>>' | '<&' | '>&') word
//!
//! `parseTop` returns one top-level list at a time, so a script's early commands run before a syntax error in a later line
//! is even looked at (as in dash). Running out of input in the middle of a construct is `error.Incomplete`: the interactive
//! shell reads another line and parses again.
const std = @import("std");
const lex = @import("lexer.zig");

pub const Redir = struct {
    fd: u8,
    op: enum { in, out, append, dup_in, dup_out },
    target: []const u8, // raw word
};

pub const Assign = struct { name: []const u8, value: []const u8 };

pub const AndOrRest = struct { is_and: bool, node: *Node };
pub const ListItem = struct { node: *Node, bg: bool, text: []const u8 };

pub const Node = union(enum) {
    simple: struct { assigns: []Assign, words: []const []const u8, redirs: []Redir },
    pipeline: struct { negate: bool, cmds: []*Node },
    andor: struct { first: *Node, rest: []AndOrRest },
    list: []ListItem,
    if_: struct { conds: []*Node, bodies: []*Node, else_body: ?*Node },
    loop: struct { cond: *Node, body: *Node, until: bool },
    for_: struct { name: []const u8, words: ?[]const []const u8, body: *Node },
    group: *Node,
    subshell: *Node,
    redirected: struct { inner: *Node, redirs: []Redir },
};

pub const ParseError = error{ Incomplete, Syntax, OutOfMemory };

pub const Parser = struct {
    arena: std.mem.Allocator,
    lexer: lex.Lexer,
    tok: lex.Tok = .eof,
    tok_start: usize = 0,
    msg: []const u8 = "",

    pub fn init(arena: std.mem.Allocator, src: []const u8) Parser {
        return .{ .arena = arena, .lexer = .{ .src = src } };
    }

    pub fn atEof(p: *Parser) bool {
        return p.lexer.pos >= p.lexer.src.len;
    }

    fn advance(p: *Parser) ParseError!void {
        // skip to the token start for the job text
        var q = p.lexer.pos;
        while (q < p.lexer.src.len and (p.lexer.src[q] == ' ' or p.lexer.src[q] == '\t')) q += 1;
        p.tok_start = q;
        p.tok = p.lexer.next() catch |e| return e;
    }

    fn fail(p: *Parser, msg: []const u8) ParseError {
        p.msg = msg;
        return error.Syntax;
    }

    fn isWord(p: *const Parser, w: []const u8) bool {
        return switch (p.tok) {
            .word => |x| std.mem.eql(u8, x, w),
            else => false,
        };
    }

    fn skipNewlines(p: *Parser) ParseError!void {
        while (p.tok == .newline) try p.advance();
    }

    /// One top-level list, ending at a newline or end of input. Null at the end of the source.
    pub fn parseTop(p: *Parser) ParseError!?*Node {
        try p.advance();
        while (p.tok == .newline) try p.advance();
        if (p.tok == .eof) return null;
        const n = try p.parseList(&.{}, true);
        if (p.tok != .newline and p.tok != .eof) return p.fail("unexpected token");
        return n;
    }

    /// Parse items until a token that ends the list (a reserved word in `stop`, `)` or `}` handled by the caller).
    fn parseList(p: *Parser, stop: []const []const u8, top: bool) ParseError!*Node {
        var items: std.ArrayList(ListItem) = .empty;
        while (true) {
            if (!top) try p.skipNewlines();
            if (p.tok == .eof) {
                if (top) break;
                return error.Incomplete;
            }
            if (top and p.tok == .newline) break;
            if (p.tok == .op and p.tok.op == .rparen) break;
            for (stop) |s| if (p.isWord(s)) {
                return p.finishList(&items);
            };
            const start = p.tok_start;
            const node = try p.parseAndOr();
            const end = p.lexer.pos;
            var bg = false;
            const text = std.mem.trim(u8, p.lexer.src[start..@min(end, p.lexer.src.len)], " \t\n;&");
            if (p.tok == .op and p.tok.op == .amp) {
                bg = true;
                try p.advance();
            } else if (p.tok == .op and p.tok.op == .semi) {
                try p.advance();
            } else if (p.tok == .newline) {
                if (top) {
                    try items.append(p.arena, .{ .node = node, .bg = false, .text = text });
                    break;
                }
                try p.advance();
            } else {
                try items.append(p.arena, .{ .node = node, .bg = false, .text = text });
                break;
            }
            try items.append(p.arena, .{ .node = node, .bg = bg, .text = text });
        }
        return p.finishList(&items);
    }

    fn finishList(p: *Parser, items: *std.ArrayList(ListItem)) ParseError!*Node {
        const n = try p.arena.create(Node);
        n.* = .{ .list = items.items };
        return n;
    }

    fn parseAndOr(p: *Parser) ParseError!*Node {
        const first = try p.parsePipeline();
        var rest: std.ArrayList(AndOrRest) = .empty;
        while (p.tok == .op and (p.tok.op == .andand or p.tok.op == .oror)) {
            const is_and = p.tok.op == .andand;
            try p.advance();
            try p.skipNewlines(); // a line may end after && or ||
            if (p.tok == .eof) return error.Incomplete;
            try rest.append(p.arena, .{ .is_and = is_and, .node = try p.parsePipeline() });
        }
        if (rest.items.len == 0) return first;
        const n = try p.arena.create(Node);
        n.* = .{ .andor = .{ .first = first, .rest = rest.items } };
        return n;
    }

    fn parsePipeline(p: *Parser) ParseError!*Node {
        var negate = false;
        if (p.isWord("!")) {
            negate = true;
            try p.advance();
        }
        var cmds: std.ArrayList(*Node) = .empty;
        try cmds.append(p.arena, try p.parseCommand());
        while (p.tok == .op and p.tok.op == .pipe) {
            try p.advance();
            try p.skipNewlines();
            if (p.tok == .eof) return error.Incomplete;
            try cmds.append(p.arena, try p.parseCommand());
        }
        if (cmds.items.len == 1 and !negate) return cmds.items[0];
        const n = try p.arena.create(Node);
        n.* = .{ .pipeline = .{ .negate = negate, .cmds = cmds.items } };
        return n;
    }

    fn expectWord(p: *Parser, w: []const u8) ParseError!void {
        if (p.tok == .eof) return error.Incomplete;
        if (!p.isWord(w)) return p.fail("expected a keyword");
        try p.advance();
    }

    fn parseCommand(p: *Parser) ParseError!*Node {
        var node: *Node = undefined;
        if (p.tok == .eof) return error.Incomplete;
        if (p.tok == .op and p.tok.op == .lparen) {
            try p.advance();
            const body = try p.parseList(&.{}, false);
            if (!(p.tok == .op and p.tok.op == .rparen)) return if (p.tok == .eof) error.Incomplete else p.fail("expected ')'");
            try p.advance();
            node = try p.arena.create(Node);
            node.* = .{ .subshell = body };
        } else if (p.isWord("{")) {
            try p.advance();
            const body = try p.parseList(&.{"}"}, false);
            try p.expectWord("}");
            node = try p.arena.create(Node);
            node.* = .{ .group = body };
        } else if (p.isWord("if")) {
            node = try p.parseIf();
        } else if (p.isWord("while") or p.isWord("until")) {
            const until = p.isWord("until");
            try p.advance();
            const cond = try p.parseList(&.{"do"}, false);
            try p.expectWord("do");
            const body = try p.parseList(&.{"done"}, false);
            try p.expectWord("done");
            node = try p.arena.create(Node);
            node.* = .{ .loop = .{ .cond = cond, .body = body, .until = until } };
        } else if (p.isWord("for")) {
            node = try p.parseFor();
        } else {
            return p.parseSimple();
        }
        // redirections after a compound command
        var redirs: std.ArrayList(Redir) = .empty;
        while (try p.tryRedir(&redirs)) {}
        if (redirs.items.len == 0) return node;
        const r = try p.arena.create(Node);
        r.* = .{ .redirected = .{ .inner = node, .redirs = redirs.items } };
        return r;
    }

    fn parseIf(p: *Parser) ParseError!*Node {
        var conds: std.ArrayList(*Node) = .empty;
        var bodies: std.ArrayList(*Node) = .empty;
        var else_body: ?*Node = null;
        try p.advance(); // if
        while (true) {
            try conds.append(p.arena, try p.parseList(&.{"then"}, false));
            try p.expectWord("then");
            try bodies.append(p.arena, try p.parseList(&.{ "elif", "else", "fi" }, false));
            if (p.isWord("elif")) {
                try p.advance();
                continue;
            }
            if (p.isWord("else")) {
                try p.advance();
                else_body = try p.parseList(&.{"fi"}, false);
            }
            try p.expectWord("fi");
            break;
        }
        const n = try p.arena.create(Node);
        n.* = .{ .if_ = .{ .conds = conds.items, .bodies = bodies.items, .else_body = else_body } };
        return n;
    }

    fn parseFor(p: *Parser) ParseError!*Node {
        try p.advance(); // for
        const name = switch (p.tok) {
            .word => |w| w,
            .eof => return error.Incomplete,
            else => return p.fail("expected a variable name after 'for'"),
        };
        try p.advance();
        var words: ?[]const []const u8 = null;
        if (p.isWord("in")) {
            try p.advance();
            var list: std.ArrayList([]const u8) = .empty;
            while (p.tok == .word) {
                try list.append(p.arena, p.tok.word);
                try p.advance();
            }
            words = list.items;
        }
        if (p.tok == .op and p.tok.op == .semi or p.tok == .newline) try p.advance();
        try p.skipNewlines();
        try p.expectWord("do");
        const body = try p.parseList(&.{"done"}, false);
        try p.expectWord("done");
        const n = try p.arena.create(Node);
        n.* = .{ .for_ = .{ .name = name, .words = words, .body = body } };
        return n;
    }

    fn tryRedir(p: *Parser, out: *std.ArrayList(Redir)) ParseError!bool {
        var fd: ?u8 = null;
        if (p.tok == .io_number) {
            fd = p.tok.io_number;
            try p.advance();
        }
        if (p.tok != .op) {
            if (fd != null) return p.fail("expected a redirection after the number");
            return false;
        }
        const op = p.tok.op;
        const kind: @FieldType(Redir, "op") = switch (op) {
            .less => .in,
            .great => .out,
            .dgreat => .append,
            .lessand => .dup_in,
            .greatand => .dup_out,
            else => {
                if (fd != null) return p.fail("expected a redirection after the number");
                return false;
            },
        };
        try p.advance();
        const target = switch (p.tok) {
            .word => |w| w,
            .eof => return error.Incomplete,
            else => return p.fail("expected a file name after the redirection"),
        };
        try p.advance();
        const default_fd: u8 = if (kind == .in or kind == .dup_in) 0 else 1;
        try out.append(p.arena, .{ .fd = fd orelse default_fd, .op = kind, .target = target });
        return true;
    }

    fn isAssign(w: []const u8) ?usize {
        const eq = std.mem.indexOfScalar(u8, w, '=') orelse return null;
        if (eq == 0) return null;
        if (std.ascii.isDigit(w[0])) return null;
        for (w[0..eq]) |c| if (!(std.ascii.isAlphanumeric(c) or c == '_')) return null;
        return eq;
    }

    fn parseSimple(p: *Parser) ParseError!*Node {
        var assigns: std.ArrayList(Assign) = .empty;
        var words: std.ArrayList([]const u8) = .empty;
        var redirs: std.ArrayList(Redir) = .empty;
        while (true) {
            if (try p.tryRedir(&redirs)) continue;
            switch (p.tok) {
                .word => |w| {
                    if (words.items.len == 0) {
                        if (isAssign(w)) |eq| {
                            try assigns.append(p.arena, .{ .name = w[0..eq], .value = w[eq + 1 ..] });
                            try p.advance();
                            continue;
                        }
                        // a reserved word cannot start a simple command
                        for ([_][]const u8{ "then", "else", "elif", "fi", "do", "done", "}" }) |r| if (std.mem.eql(u8, w, r)) return p.fail("unexpected reserved word");
                    }
                    try words.append(p.arena, w);
                    try p.advance();
                },
                else => break,
            }
        }
        if (words.items.len == 0 and assigns.items.len == 0 and redirs.items.len == 0) {
            return p.fail(switch (p.tok) {
                .op => "unexpected operator",
                else => "missing command",
            });
        }
        const n = try p.arena.create(Node);
        n.* = .{ .simple = .{ .assigns = assigns.items, .words = words.items, .redirs = redirs.items } };
        return n;
    }
};

test "a pipeline and a list" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var p = Parser.init(arena.allocator(), "echo a | wc -l; echo b && echo c &\n");
    const n = (try p.parseTop()).?;
    try std.testing.expectEqual(@as(usize, 2), n.list.len);
    try std.testing.expect(n.list[0].node.* == .pipeline);
    try std.testing.expect(n.list[1].node.* == .andor);
    try std.testing.expect(n.list[1].bg);
}

test "if needs fi: incomplete input" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var p = Parser.init(arena.allocator(), "if true; then echo x\n");
    try std.testing.expectError(error.Incomplete, p.parseTop());
}

test "syntax errors" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var p = Parser.init(arena.allocator(), "echo a ; ; echo b\n");
    try std.testing.expectError(error.Syntax, p.parseTop());
}
