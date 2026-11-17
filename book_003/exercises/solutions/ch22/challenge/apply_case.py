#!/usr/bin/env python3
"""apply_case.py DIR - the solution of the Chapter 22 challenge, as edits to a copy of the chapter's src/: `case WORD in pat|pat) list ;; ... esac`."""
import sys, os
d = os.path.join(sys.argv[1], "src")
def edit(name, pairs):
    p = os.path.join(d, name); s = open(p).read()
    for a, b in pairs:
        assert a in s, (name, a[:40])
        s = s.replace(a, b, 1)
    open(p, "w").write(s)

# lexer: the token `;;`
edit("lexer.zig", [
    ("pub const Op = enum { semi, amp,", "pub const Op = enum { dsemi, semi, amp,"),
    ("            ';' => {\n                l.pos += 1;\n                return .{ .op = .semi };\n            },",
     "            ';' => {\n                if (c2 == ';') {\n                    l.pos += 2;\n                    return .{ .op = .dsemi };\n                }\n                l.pos += 1;\n                return .{ .op = .semi };\n            },"),
])
# parser: the node, the grammar rule, and "a list ends at ;;"
edit("parser.zig", [
    ("pub const Node = union(enum) {", "pub const CaseItem = struct { patterns: []const []const u8, body: *Node };\n\npub const Node = union(enum) {\n    case_: struct { word: []const u8, items: []CaseItem },"),
    ("            if (p.tok == .op and p.tok.op == .rparen) break;\n            for (stop)", "            if (p.tok == .op and (p.tok.op == .rparen or p.tok.op == .dsemi)) break;\n            for (stop)"),
    ("        } else if (p.isWord(\"for\")) {\n            node = try p.parseFor();",
     "        } else if (p.isWord(\"for\")) {\n            node = try p.parseFor();\n        } else if (p.isWord(\"case\")) {\n            node = try p.parseCase();"),
    ("    fn parseIf(p: *Parser)", '''    fn parseCase(p: *Parser) ParseError!*Node {
        try p.advance(); // case
        const word = switch (p.tok) {
            .word => |w| w,
            .eof => return error.Incomplete,
            else => return p.fail("expected a word after 'case'"),
        };
        try p.advance();
        try p.expectWord("in");
        var items: std.ArrayList(CaseItem) = .empty;
        while (true) {
            try p.skipNewlines();
            if (p.tok == .eof) return error.Incomplete;
            if (p.isWord("esac")) break;
            if (p.tok == .op and p.tok.op == .lparen) try p.advance(); // the optional ( before the patterns
            var pats: std.ArrayList([]const u8) = .empty;
            while (true) {
                switch (p.tok) {
                    .word => |w| try pats.append(p.arena, w),
                    .eof => return error.Incomplete,
                    else => return p.fail("expected a pattern"),
                }
                try p.advance();
                if (p.tok == .op and p.tok.op == .pipe) {
                    try p.advance();
                    continue;
                }
                break;
            }
            if (!(p.tok == .op and p.tok.op == .rparen)) return if (p.tok == .eof) error.Incomplete else p.fail("expected ')' after the patterns");
            try p.advance();
            const body = try p.parseList(&.{"esac"}, false);
            try items.append(p.arena, .{ .patterns = pats.items, .body = body });
            if (p.tok == .op and p.tok.op == .dsemi) try p.advance();
        }
        try p.expectWord("esac");
        const n = try p.arena.create(Node);
        n.* = .{ .case_ = .{ .word = word, .items = items.items } };
        return n;
    }

    fn parseIf(p: *Parser)'''),
])
# expansion of a pattern word keeps the quoted flags
edit("expand.zig", [("/// A word that is not split or globbed", '''/// A case pattern: expanded without splitting, with each byte's quoted flag kept (a quoted * is a literal *).
pub fn expandPattern(sh: *Shell, a: Allocator, raw: []const u8) Error!Field {
    var b: Builder = .{ .a = a, .split_enabled = false };
    try expandInto(sh, &b, raw, false);
    return .{ .text = try a.dupe(u8, b.cur.items), .quoted = try a.dupe(bool, b.curq.items) };
}

/// A word that is not split or globbed''')])
# execution
edit("shell.zig", [("            .group => |g| return sh.exec(a, g, in_child),", '''            .case_ => |c| {
                const word = expand.expandSingle(sh, a, c.word) catch return 1;
                for (c.items) |item| for (item.patterns) |pat| {
                    const f = expand.expandPattern(sh, a, pat) catch return 1;
                    if (expand.fnmatch(f.text, f.quoted, word)) return sh.exec(a, item.body, in_child);
                };
                return 0;
            },
            .group => |g| return sh.exec(a, g, in_child),''')])
