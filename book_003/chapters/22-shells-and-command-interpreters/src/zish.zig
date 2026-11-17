//! zish: a small POSIX-style shell. `zish -c 'text'`, `zish script.sh [args]`, or `zish` (reads standard input; interactive
//! with job control when standard input is a terminal).
//! Not implemented, and said so in the chapter: functions, case, here-documents, traps, `set -e/-x`, aliases, history, line
//! editing, `${x#pat}` forms, wait-for-job notification outside prompts.
const std = @import("std");
const sys = @import("sys.zig");
pub const shell = @import("shell.zig");
pub const lexer = @import("lexer.zig");
pub const parser = @import("parser.zig");
pub const expand = @import("expand.zig");
pub const builtins = @import("builtins.zig");

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const argv = try init.minimal.args.toSlice(arena);
    var sh = try shell.Shell.init(init.gpa, init.minimal.environ.block.slice);
    var buf: [4096]u8 = undefined;
    if (sys.getcwd(&buf)) |c| sh.setVar("PWD", c, true);

    var i: usize = 1;
    var command: ?[]const u8 = null;
    if (i < argv.len and std.mem.eql(u8, argv[i], "-c")) {
        if (i + 1 >= argv.len) {
            sys.err("zish: -c: option requires an argument\n", .{});
            sys.exit(2);
        }
        command = argv[i + 1];
        i += 2;
        if (i < argv.len) {
            sh.arg0 = argv[i];
            i += 1;
        }
        sh.params = argv[i..];
        sys.setSignal(.PIPE, .default);
        sys.exit(sh.runString(command.?));
    }
    if (i < argv.len) { // a script file
        const z = argv[i];
        sh.arg0 = z;
        sh.params = argv[i + 1 ..];
        const rc = sys.open(z, .read);
        if (sys.errno(rc) != .SUCCESS) {
            sys.err("zish: {s}: {s}\n", .{ z, sys.strerror(sys.errno(rc)) });
            sys.exit(127);
        }
        const fd: i32 = @intCast(rc);
        var all: std.ArrayList(u8) = .empty;
        while (true) {
            const n = sys.read(fd, &buf);
            if (n == 0) break;
            try all.appendSlice(arena, buf[0..n]);
        }
        sys.setSignal(.PIPE, .default);
        sys.exit(sh.runString(all.items));
    }

    // standard input: a terminal gets prompts and job control, anything else is just a script read to the end
    sys.setSignal(.PIPE, .default);
    sh.interactive = sys.isatty(0);
    if (sh.interactive) {
        sys.setSignal(.INT, .ignore);
        sys.setSignal(.QUIT, .ignore);
        sys.setSignal(.TSTP, .ignore);
        sys.setSignal(.TTIN, .ignore);
        sys.setSignal(.TTOU, .ignore);
        sys.setpgid(0, 0);
        sh.shell_pgid = sys.getpid();
        sys.tcsetpgrp(0, sh.shell_pgid);
        try repl(&sh);
        sh.hangupJobs();
        sys.exit(sh.status);
    }
    var all: std.ArrayList(u8) = .empty;
    while (true) {
        const n = sys.read(0, &buf);
        if (n == 0) break;
        try all.appendSlice(arena, buf[0..n]);
    }
    sys.exit(sh.runString(all.items));
}

/// The interactive loop: prompt, read a line, and keep reading lines (prompt `> `) while the command is incomplete.
fn repl(sh: *shell.Shell) !void {
    const gpa = sh.gpa;
    var pending: std.ArrayList(u8) = .empty;
    var line_buf: [4096]u8 = undefined;
    while (true) {
        sh.reapJobs();
        sys.err("{s}", .{if (pending.items.len == 0) "zish$ " else "> "});
        // read one line, byte by byte (the terminal is in canonical mode, so a read returns a line at a time)
        var line_end: usize = 0;
        var eof = false;
        while (true) {
            const n = sys.read(0, line_buf[line_end..][0..1]);
            if (n == 0) {
                eof = true;
                break;
            }
            line_end += 1;
            if (line_buf[line_end - 1] == '\n' or line_end == line_buf.len) break;
        }
        if (eof and line_end == 0) {
            sys.err("\n", .{});
            if (pending.items.len > 0) sys.err("zish: syntax error: unexpected end of input\n", .{});
            return;
        }
        try pending.appendSlice(gpa, line_buf[0..line_end]);
        // is the command complete? Parse in a scratch arena; Incomplete means "read another line"
        var scratch = std.heap.ArenaAllocator.init(gpa);
        defer scratch.deinit();
        var p = parser.Parser.init(scratch.allocator(), pending.items);
        var incomplete = false;
        while (true) {
            _ = p.parseTop() catch |e| {
                if (e == error.Incomplete) incomplete = true;
                break;
            } orelse break;
        }
        if (incomplete and !eof) continue;
        const text = try pending.toOwnedSlice(gpa);
        defer gpa.free(text);
        _ = sh.runString(text);
    }
}

test {
    _ = lexer;
    _ = parser;
    _ = expand;
    _ = shell;
}
