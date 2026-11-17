//! Builtin commands: the ones that must run inside the shell process because they change the shell (cd, exit, export, ...)
//! or because starting a process for them would be silly (echo, true, :).
const std = @import("std");
const sys = @import("sys.zig");
const shell = @import("shell.zig");
const Shell = shell.Shell;
const Allocator = std.mem.Allocator;
const linux = sys.linux;

const names = [_][]const u8{
    ":", "true", "false", "cd", "pwd", "echo", "exit", "export", "unset", "shift", "set", "read", "eval", ".", "exec",
    "jobs", "fg", "bg", "wait", "kill", "break", "continue", "command",
};

pub fn isBuiltin(name: []const u8) bool {
    for (names) |n| if (std.mem.eql(u8, n, name)) return true;
    return false;
}

pub fn run(sh: *Shell, a: Allocator, argv: []const []const u8) u8 {
    const n = argv[0];
    const args = argv[1..];
    if (std.mem.eql(u8, n, ":") or std.mem.eql(u8, n, "true")) return 0;
    if (std.mem.eql(u8, n, "false")) return 1;
    if (std.mem.eql(u8, n, "echo")) return echo(a, args);
    if (std.mem.eql(u8, n, "pwd")) {
        var buf: [4096]u8 = undefined;
        const cwd = sys.getcwd(&buf) orelse return 1;
        sys.out("{s}\n", .{cwd});
        return 0;
    }
    if (std.mem.eql(u8, n, "cd")) return cd(sh, a, args);
    if (std.mem.eql(u8, n, "exit")) {
        sh.hangupJobs();
        if (args.len == 0) sys.exit(sh.status);
        const v = std.fmt.parseInt(i64, args[0], 10) catch {
            sys.err("zish: exit: Illegal number: {s}\n", .{args[0]});
            sys.exit(2);
        };
        sys.exit(@truncate(@as(u64, @bitCast(v))));
    }
    if (std.mem.eql(u8, n, "export")) return exportCmd(sh, a, args);
    if (std.mem.eql(u8, n, "unset")) {
        for (args) |v| if (!std.mem.eql(u8, v, "-v")) sh.unsetVar(v);
        return 0;
    }
    if (std.mem.eql(u8, n, "shift")) {
        const k: usize = if (args.len > 0) (std.fmt.parseInt(usize, args[0], 10) catch return 2) else 1;
        if (k > sh.params.len) {
            sys.err("zish: shift: can't shift that many\n", .{});
            return 2;
        }
        sh.params = sh.params[k..];
        return 0;
    }
    if (std.mem.eql(u8, n, "set")) {
        if (args.len >= 1 and std.mem.eql(u8, args[0], "--")) {
            const copy = sh.gpa.alloc([]const u8, args.len - 1) catch return 1;
            for (args[1..], 0..) |p, k| copy[k] = sh.gpa.dupe(u8, p) catch return 1;
            sh.params = copy;
            return 0;
        }
        if (args.len == 0) return exportCmd(sh, a, &.{}) * 0;
        sys.err("zish: set: options are not supported (only `set --`)\n", .{});
        return 2;
    }
    if (std.mem.eql(u8, n, "read")) return read(sh, a, args);
    if (std.mem.eql(u8, n, "eval")) {
        const text = std.mem.join(a, " ", args) catch return 1;
        return sh.runString(text);
    }
    if (std.mem.eql(u8, n, ".")) {
        if (args.len == 0) {
            sys.err("zish: .: filename argument required\n", .{});
            return 2;
        }
        const z = a.dupeSentinel(u8, args[0], 0) catch return 1;
        const rc = sys.open(z, .read);
        if (sys.errno(rc) != .SUCCESS) {
            sys.err("zish: .: {s}: {s}\n", .{ args[0], sys.strerror(sys.errno(rc)) });
            return 2;
        }
        const fd: i32 = @intCast(rc);
        var all: std.ArrayList(u8) = .empty;
        var buf: [4096]u8 = undefined;
        while (true) {
            const got = sys.read(fd, &buf);
            if (got == 0) break;
            all.appendSlice(a, buf[0..got]) catch return 1;
        }
        sys.close(fd);
        return sh.runString(all.items);
    }
    if (std.mem.eql(u8, n, "exec")) {
        if (args.len == 0) return 0;
        const prep: shell.Prepared = .{ .argv = args, .assigns = &.{}, .redirs = &.{} };
        sh.execExternalPublic(a, prep);
    }
    if (std.mem.eql(u8, n, "break") or std.mem.eql(u8, n, "continue")) {
        if (sh.loop_depth == 0) return 0;
        const k: u32 = if (args.len > 0) (std.fmt.parseInt(u32, args[0], 10) catch 1) else 1;
        sh.break_levels = @max(1, @min(k, sh.loop_depth));
        sh.is_continue = std.mem.eql(u8, n, "continue");
        return 0;
    }
    if (std.mem.eql(u8, n, "jobs")) {
        for (sh.jobs.items, 0..) |j, k| {
            const st = switch (j.state) {
                .running => "Running",
                .stopped => "Stopped",
                .done => "Done",
            };
            sys.out("[{d}]{s}  {s}  {s}{s}\n", .{ j.id, if (k == sh.jobs.items.len - 1) "+" else " ", st, j.text, if (j.state == .running and j.background) " &" else "" });
        }
        return 0;
    }
    if (std.mem.eql(u8, n, "fg")) {
        const j = sh.findJob(if (args.len > 0) args[0] else null) orelse {
            sys.err("zish: fg: no such job\n", .{});
            return 1;
        };
        return sh.foreground(j);
    }
    if (std.mem.eql(u8, n, "bg")) {
        const j = sh.findJob(if (args.len > 0) args[0] else null) orelse {
            sys.err("zish: bg: no such job\n", .{});
            return 1;
        };
        _ = sys.kill(-j.pgid, .CONT);
        j.state = .running;
        j.background = true;
        sys.err("[{d}]+ {s} &\n", .{ j.id, j.text });
        return 0;
    }
    if (std.mem.eql(u8, n, "command")) return commandCmd(sh, a, args);
    if (std.mem.eql(u8, n, "wait")) return waitCmd(sh, args);
    if (std.mem.eql(u8, n, "kill")) return killCmd(sh, args);
    return 127;
}

fn echo(a: Allocator, args: []const []const u8) u8 {
    var start: usize = 0;
    var newline = true;
    if (args.len > 0 and std.mem.eql(u8, args[0], "-n")) {
        newline = false;
        start = 1;
    }
    var out: std.ArrayList(u8) = .empty;
    for (args[start..], 0..) |w, k| {
        if (k > 0) out.append(a, ' ') catch return 1;
        var i: usize = 0;
        while (i < w.len) : (i += 1) {
            if (w[i] != '\\' or i + 1 >= w.len) {
                out.append(a, w[i]) catch return 1;
                continue;
            }
            i += 1;
            switch (w[i]) {
                'a' => out.append(a, 7) catch return 1,
                'b' => out.append(a, 8) catch return 1,
                'f' => out.append(a, 12) catch return 1,
                'n' => out.append(a, 10) catch return 1,
                'r' => out.append(a, 13) catch return 1,
                't' => out.append(a, 9) catch return 1,
                'v' => out.append(a, 11) catch return 1,
                '\\' => out.append(a, '\\') catch return 1,
                'c' => { // \c: stop here, and no newline
                    sys.writeAll(1, out.items);
                    return 0;
                },
                '0' => {
                    var v: u32 = 0;
                    var d: usize = 0;
                    while (d < 3 and i + 1 < w.len and w[i + 1] >= '0' and w[i + 1] <= '7') : (d += 1) {
                        i += 1;
                        v = v * 8 + (w[i] - '0');
                    }
                    out.append(a, @truncate(v)) catch return 1;
                },
                else => {
                    out.append(a, '\\') catch return 1;
                    out.append(a, w[i]) catch return 1;
                },
            }
        }
    }
    if (newline) out.append(a, '\n') catch return 1;
    return if (sys.writeOk(1, out.items)) 0 else 1;
}

fn cd(sh: *Shell, a: Allocator, args: []const []const u8) u8 {
    var target: []const u8 = undefined;
    var print = false;
    if (args.len == 0) {
        target = sh.getVar("HOME") orelse {
            sys.err("zish: cd: HOME not set\n", .{});
            return 1;
        };
    } else if (std.mem.eql(u8, args[0], "-")) {
        target = sh.getVar("OLDPWD") orelse {
            sys.err("zish: cd: OLDPWD not set\n", .{});
            return 1;
        };
        print = true;
    } else target = args[0];
    const z = a.dupeSentinel(u8, target, 0) catch return 1;
    var buf: [4096]u8 = undefined;
    const old = if (sys.getcwd(&buf)) |c| a.dupe(u8, c) catch "" else "";
    const e = sys.chdir(z);
    if (e != .SUCCESS) {
        sys.err("zish: cd: can't cd to {s}\n", .{target});
        return 2;
    }
    sh.setVar("OLDPWD", old, true);
    if (sys.getcwd(&buf)) |c| sh.setVar("PWD", c, true);
    if (print) sys.out("{s}\n", .{sh.getVar("PWD") orelse ""});
    return 0;
}

fn exportCmd(sh: *Shell, a: Allocator, args: []const []const u8) u8 {
    if (args.len == 0) {
        var list: std.ArrayList([]const u8) = .empty;
        var it = sh.vars.iterator();
        while (it.next()) |e| if (e.value_ptr.exported) list.append(a, e.key_ptr.*) catch return 1;
        std.mem.sort([]const u8, list.items, {}, struct {
            fn lt(_: void, x: []const u8, y: []const u8) bool {
                return std.mem.order(u8, x, y) == .lt;
            }
        }.lt);
        for (list.items) |k| sys.out("export {s}='{s}'\n", .{ k, sh.getVar(k) orelse "" });
        return 0;
    }
    for (args) |arg| {
        if (std.mem.indexOfScalar(u8, arg, '=')) |eq| {
            sh.setVar(arg[0..eq], arg[eq + 1 ..], true);
        } else if (sh.getVar(arg)) |v| {
            sh.setVar(arg, v, true);
        } else sh.setVar(arg, "", true);
    }
    return 0;
}

fn read(sh: *Shell, a: Allocator, args: []const []const u8) u8 {
    var raw = false;
    var vars: std.ArrayList([]const u8) = .empty;
    for (args) |x| {
        if (std.mem.eql(u8, x, "-r")) raw = true else vars.append(a, x) catch return 1;
    }
    if (vars.items.len == 0) vars.append(a, "REPLY") catch return 1;
    var line: std.ArrayList(u8) = .empty;
    var got_any = false;
    var eof = false;
    while (true) {
        var c: [1]u8 = undefined;
        if (sys.read(0, &c) == 0) {
            eof = true;
            break;
        }
        got_any = true;
        if (c[0] == '\n') break;
        if (c[0] == '\\' and !raw) {
            var d: [1]u8 = undefined;
            if (sys.read(0, &d) == 0) break;
            if (d[0] == '\n') continue; // a backslash-newline joins lines
            line.append(a, d[0]) catch return 1;
            continue;
        }
        line.append(a, c[0]) catch return 1;
    }
    var rest: []const u8 = std.mem.trim(u8, line.items, " \t");
    for (vars.items, 0..) |name, k| {
        if (k == vars.items.len - 1) {
            sh.setVar(name, rest, false);
        } else {
            const end = std.mem.indexOfAny(u8, rest, " \t") orelse rest.len;
            sh.setVar(name, rest[0..end], false);
            rest = std.mem.trimStart(u8, rest[end..], " \t");
        }
    }
    return if (eof and !got_any) 1 else 0;
}

fn waitCmd(sh: *Shell, args: []const []const u8) u8 {
    if (args.len == 0) {
        while (sys.wait(-1, 0) != null) {}
        for (sh.jobs.items) |j| {
            sh.gpa.free(j.pids);
            sh.gpa.free(j.text);
        }
        sh.jobs.clearRetainingCapacity();
        return 0;
    }
    var st: u8 = 0;
    for (args) |x| {
        const pid: i32 = if (sh.findJob(x)) |j| j.pid else std.fmt.parseInt(i32, x, 10) catch {
            sys.err("zish: wait: {s}: bad job or pid\n", .{x});
            return 127;
        };
        if (sys.wait(pid, 0)) |w| st = Shell.statusOf(w.status) else st = 127;
        for (sh.jobs.items, 0..) |j, k| if (j.pid == pid) {
            sh.gpa.free(j.pids);
            sh.gpa.free(j.text);
            _ = sh.jobs.orderedRemove(k);
            break;
        };
    }
    return st;
}

fn signalByName(s: []const u8) ?linux.SIG {
    const table = [_]struct { []const u8, u8 }{
        .{ "HUP", 1 }, .{ "INT", 2 }, .{ "QUIT", 3 }, .{ "KILL", 9 }, .{ "USR1", 10 }, .{ "USR2", 12 },
        .{ "TERM", 15 }, .{ "CONT", 18 }, .{ "STOP", 19 }, .{ "TSTP", 20 },
    };
    const name = if (std.mem.startsWith(u8, s, "SIG")) s[3..] else s;
    for (table) |t| if (std.mem.eql(u8, name, t[0])) return @enumFromInt(t[1]);
    const n = std.fmt.parseInt(u8, s, 10) catch return null;
    return @enumFromInt(n);
}

fn killCmd(sh: *Shell, args: []const []const u8) u8 {
    var sig: linux.SIG = .TERM;
    var i: usize = 0;
    if (args.len > 0 and args[0].len > 1 and args[0][0] == '-') {
        if (std.mem.eql(u8, args[0], "-s") and args.len > 1) {
            sig = signalByName(args[1]) orelse return 2;
            i = 2;
        } else {
            sig = signalByName(args[0][1..]) orelse {
                sys.err("zish: kill: bad signal {s}\n", .{args[0]});
                return 2;
            };
            i = 1;
        }
    }
    var st: u8 = 0;
    while (i < args.len) : (i += 1) {
        const x = args[i];
        var target: i32 = undefined;
        if (x.len > 0 and x[0] == '%') {
            const j = sh.findJob(x) orelse {
                sys.err("zish: kill: {s}: no such job\n", .{x});
                st = 1;
                continue;
            };
            target = -j.pgid;
            if (!sh.interactive) target = j.pid;
        } else target = std.fmt.parseInt(i32, x, 10) catch {
            sys.err("zish: kill: {s}: bad pid\n", .{x});
            st = 1;
            continue;
        };
        if (!sys.kill(target, sig)) {
            sys.err("zish: kill: {s}: No such process\n", .{x});
            st = 1;
        }
    }
    return st;
}

/// command -v NAME: say how NAME would be run (builtin, or the path found on PATH); status 1 if it would not run.
/// `command NAME args` runs NAME as a builtin or an external command.
fn commandCmd(sh: *Shell, a: Allocator, args: []const []const u8) u8 {
    if (args.len >= 2 and std.mem.eql(u8, args[0], "-v")) {
        var st: u8 = 0;
        for (args[1..]) |name| {
            if (isBuiltin(name)) {
                sys.out("{s}\n", .{name});
                continue;
            }
            if (sh.findInPath(a, name)) |p| sys.out("{s}\n", .{p}) else st = 1;
        }
        return st;
    }
    if (args.len == 0) return 0;
    if (isBuiltin(args[0])) return run(sh, a, args);
    const prep: shell.Prepared = .{ .argv = args, .assigns = &.{}, .redirs = &.{} };
    return sh.runExternal(a, prep);
}
