//! The lexer: source text -> tokens. A word keeps its quotes and `$` text exactly as written ("raw"); the expander
//! (expand.zig) removes the quotes later, because only then is it known which characters were quoted.
const std = @import("std");

pub const Op = enum { semi, amp, andand, oror, pipe, lparen, rparen, less, great, dgreat, lessand, greatand };

pub const Tok = union(enum) {
    word: []const u8,
    io_number: u8, // the 2 in `2>file`
    op: Op,
    newline,
    eof,
};

pub const LexError = error{ Incomplete, Syntax };

pub const Lexer = struct {
    src: []const u8,
    pos: usize = 0,
    /// Why the last Syntax error happened.
    msg: []const u8 = "",

    pub fn peekByte(l: *const Lexer) ?u8 {
        return if (l.pos < l.src.len) l.src[l.pos] else null;
    }

    fn isBreak(c: u8) bool {
        return switch (c) {
            ' ', '\t', '\n', ';', '&', '|', '(', ')', '<', '>' => true,
            else => false,
        };
    }

    pub fn next(l: *Lexer) LexError!Tok {
        // blanks and comments
        while (l.pos < l.src.len) {
            const c = l.src[l.pos];
            if (c == ' ' or c == '\t') {
                l.pos += 1;
            } else if (c == '\\' and l.pos + 1 < l.src.len and l.src[l.pos + 1] == '\n') {
                l.pos += 2; // a backslash-newline joins lines
            } else if (c == '#') {
                while (l.pos < l.src.len and l.src[l.pos] != '\n') l.pos += 1;
            } else break;
        }
        if (l.pos >= l.src.len) return .eof;
        const c = l.src[l.pos];
        const c2: u8 = if (l.pos + 1 < l.src.len) l.src[l.pos + 1] else 0;
        switch (c) {
            '\n' => {
                l.pos += 1;
                return .newline;
            },
            ';' => {
                l.pos += 1;
                return .{ .op = .semi };
            },
            '&' => {
                l.pos += if (c2 == '&') 2 else 1;
                return .{ .op = if (c2 == '&') .andand else .amp };
            },
            '|' => {
                l.pos += if (c2 == '|') 2 else 1;
                return .{ .op = if (c2 == '|') .oror else .pipe };
            },
            '(' => {
                l.pos += 1;
                return .{ .op = .lparen };
            },
            ')' => {
                l.pos += 1;
                return .{ .op = .rparen };
            },
            '<' => {
                if (c2 == '&') {
                    l.pos += 2;
                    return .{ .op = .lessand };
                }
                l.pos += 1;
                return .{ .op = .less };
            },
            '>' => {
                if (c2 == '>') {
                    l.pos += 2;
                    return .{ .op = .dgreat };
                }
                if (c2 == '&') {
                    l.pos += 2;
                    return .{ .op = .greatand };
                }
                l.pos += 1;
                return .{ .op = .great };
            },
            else => {},
        }
        const start = l.pos;
        try l.scanWord();
        const w = l.src[start..l.pos];
        // a word of digits right before < or > is a file-descriptor number
        if (l.peekByte()) |n| if ((n == '<' or n == '>') and w.len == 1 and std.ascii.isDigit(w[0])) return .{ .io_number = w[0] - '0' };
        return .{ .word = w };
    }

    fn scanWord(l: *Lexer) LexError!void {
        while (l.pos < l.src.len) {
            const c = l.src[l.pos];
            if (isBreak(c)) return;
            switch (c) {
                '\\' => {
                    if (l.pos + 1 >= l.src.len) {
                        l.pos += 1;
                        return;
                    }
                    l.pos += 2;
                },
                '\'' => {
                    const e = std.mem.indexOfScalarPos(u8, l.src, l.pos + 1, '\'') orelse return error.Incomplete;
                    l.pos = e + 1;
                },
                '"' => try l.scanDouble(),
                '`' => {
                    l.pos += 1;
                    while (true) {
                        if (l.pos >= l.src.len) return error.Incomplete;
                        if (l.src[l.pos] == '\\') l.pos += 1 else if (l.src[l.pos] == '`') break;
                        l.pos += 1;
                    }
                    l.pos += 1;
                },
                '$' => try l.scanDollar(),
                else => l.pos += 1,
            }
        }
    }

    fn scanDouble(l: *Lexer) LexError!void {
        l.pos += 1; // the opening quote
        while (true) {
            if (l.pos >= l.src.len) return error.Incomplete;
            const c = l.src[l.pos];
            if (c == '"') {
                l.pos += 1;
                return;
            }
            if (c == '\\') {
                l.pos += 2;
            } else if (c == '$') {
                try l.scanDollar();
            } else if (c == '`') {
                l.pos += 1;
                while (true) {
                    if (l.pos >= l.src.len) return error.Incomplete;
                    if (l.src[l.pos] == '\\') l.pos += 1 else if (l.src[l.pos] == '`') break;
                    l.pos += 1;
                }
                l.pos += 1;
            } else l.pos += 1;
        }
    }

    /// At a '$': skip `$(...)`, `$((...))` and `${...}` as one unit (they may contain spaces and quotes); a plain `$x` is one character here.
    fn scanDollar(l: *Lexer) LexError!void {
        l.pos += 1;
        if (l.pos >= l.src.len) return;
        const c = l.src[l.pos];
        if (c == '(') {
            l.pos += 1;
            var depth: usize = 1;
            while (depth > 0) {
                if (l.pos >= l.src.len) return error.Incomplete;
                const d = l.src[l.pos];
                switch (d) {
                    '(' => {
                        depth += 1;
                        l.pos += 1;
                    },
                    ')' => {
                        depth -= 1;
                        l.pos += 1;
                    },
                    '\'' => {
                        const e = std.mem.indexOfScalarPos(u8, l.src, l.pos + 1, '\'') orelse return error.Incomplete;
                        l.pos = e + 1;
                    },
                    '"' => try l.scanDouble(),
                    '\\' => l.pos += 2,
                    else => l.pos += 1,
                }
            }
        } else if (c == '{') {
            const e = std.mem.indexOfScalarPos(u8, l.src, l.pos, '}') orelse return error.Incomplete;
            l.pos = e + 1;
        }
    }
};

test "tokens" {
    var l: Lexer = .{ .src = "echo 'a b' \"c d\" >out 2>&1 | wc -l; ls && true # comment\n" };
    try std.testing.expectEqualStrings("echo", (try l.next()).word);
    try std.testing.expectEqualStrings("'a b'", (try l.next()).word);
    try std.testing.expectEqualStrings("\"c d\"", (try l.next()).word);
    try std.testing.expectEqual(Op.great, (try l.next()).op);
    try std.testing.expectEqualStrings("out", (try l.next()).word);
    try std.testing.expectEqual(@as(u8, 2), (try l.next()).io_number);
    try std.testing.expectEqual(Op.greatand, (try l.next()).op);
    try std.testing.expectEqualStrings("1", (try l.next()).word);
    try std.testing.expectEqual(Op.pipe, (try l.next()).op);
}

test "unterminated quote asks for more input" {
    var l: Lexer = .{ .src = "echo 'abc" };
    _ = try l.next();
    try std.testing.expectError(error.Incomplete, l.next());
}

test "substitutions are single words" {
    var l: Lexer = .{ .src = "x=$(echo a b) $((1 + 2)) ${v:-a b}" };
    try std.testing.expectEqualStrings("x=$(echo a b)", (try l.next()).word);
    try std.testing.expectEqualStrings("$((1 + 2))", (try l.next()).word);
    try std.testing.expectEqualStrings("${v:-a b}", (try l.next()).word);
}
