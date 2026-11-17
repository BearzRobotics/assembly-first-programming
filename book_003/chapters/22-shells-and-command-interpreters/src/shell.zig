//! The shell proper: variables, execution of the tree, pipelines, redirections, job control and the builtins.
const std = @import("std");
const sys = @import("sys.zig");
const parser = @import("parser.zig");
const expand = @import("expand.zig");
const builtins = @import("builtins.zig");
const Node = parser.Node;
const Allocator = std.mem.Allocator;
const linux = sys.linux;
const config = @import("config");

fn bugIs(name: []const u8) bool {
    return config.bug.len > 0 and std.mem.eql(u8, config.bug, name);
}

pub const Var = struct { value: []const u8, exported: bool };

pub const JobState = enum { running, stopped, done };

pub const Job = struct {
    id: u32,
    pgid: i32,
    pid: i32, // the last (or only) process: its status is the job's
    pids: []i32,
    state: JobState,
    status: u8 = 0,
    text: []const u8,
    background: bool,
};

pub const Prepared = struct {
    argv: []const []const u8,
    assigns: []const [2][]const u8,
    redirs: []const parser.Redir,
};

pub const Shell = struct {
    gpa: Allocator,
    vars: std.StringHashMap(Var),
    params: []const []const u8 = &.{},
    arg0: []const u8 = "zish",
    status: u8 = 0,
    pid: i32 = 0,
    interactive: bool = false,
    shell_pgid: i32 = 0,
    jobs: std.ArrayList(Job) = .empty,
    next_job: u32 = 1,
    last_bg: i32 = 0,
    cmdsub_ran: bool = false,
    cmdsub_status: u8 = 0,
    break_levels: u32 = 0, // `break N` / `continue N` in flight
    is_continue: bool = false,
    loop_depth: u32 = 0,
    cur_text: []const u8 = "", // the source text of the list item being run (for job lists)

    pub fn init(gpa: Allocator, environ: [:null]const ?[*:0]const u8) !Shell {
        var sh: Shell = .{ .gpa = gpa, .vars = std.StringHashMap(Var).init(gpa), .pid = sys.getpid() };
        for (environ) |e| {
            const s = std.mem.span(e orelse continue);
            const eq = std.mem.indexOfScalar(u8, s, '=') orelse continue;
            sh.setVar(s[0..eq], s[eq + 1 ..], true);
        }
        if (sh.getVar("PATH") == null) sh.setVar("PATH", "/usr/local/bin:/usr/bin:/bin", true);
        return sh;
    }

    pub fn deinit(sh: *Shell) void {
        var it = sh.vars.iterator();
        while (it.next()) |e| {
            sh.gpa.free(e.key_ptr.*);
            sh.gpa.free(e.value_ptr.value);
        }
        sh.vars.deinit();
    }

    pub fn getVar(sh: *Shell, name: []const u8) ?[]const u8 {
        return if (sh.vars.get(name)) |v| v.value else null;
    }

    pub fn setVar(sh: *Shell, name: []const u8, value: []const u8, exported: bool) void {
        const v = sh.gpa.dupe(u8, value) catch return;
        if (sh.vars.getEntry(name)) |e| {
            sh.gpa.free(e.value_ptr.value);
            e.value_ptr.value = v;
            if (exported) e.value_ptr.exported = true;
            return;
        }
        const k = sh.gpa.dupe(u8, name) catch return;
        sh.vars.put(k, .{ .value = v, .exported = exported }) catch {};
    }

    pub fn unsetVar(sh: *Shell, name: []const u8) void {
        if (sh.vars.fetchRemove(name)) |kv| {
            sh.gpa.free(kv.key);
            sh.gpa.free(kv.value.value);
        }
    }

    /// `$(...)`: run `text` in a child with its standard output captured, return the output without trailing newlines.
    pub fn commandSubstitution(sh: *Shell, a: Allocator, text: []const u8) ![]const u8 {
        const fds = sys.pipe() catch return "";
        const pid = sys.fork() catch return "";
        if (pid == 0) {
            sys.setSignal(.PIPE, .default);
            _ = sys.dup2(fds[1], 1);
            sys.close(fds[0]);
            sys.close(fds[1]);
            sh.interactive = false;
            sh.jobs = .empty;
            const st = sh.runString(text);
            sys.exit(st);
        }
        sys.close(fds[1]);
        var out: std.ArrayList(u8) = .empty;
        var buf: [4096]u8 = undefined;
        while (true) {
            const n = sys.read(fds[0], &buf);
            if (n == 0) break;
            try out.appendSlice(a, buf[0..n]);
        }
        sys.close(fds[0]);
        if (sys.wait(pid, 0)) |w| {
            sh.cmdsub_status = statusOf(w.status);
            sh.cmdsub_ran = true;
        }
        var end = out.items.len;
        while (end > 0 and out.items[end - 1] == '\n') end -= 1;
        return out.items[0..end];
    }

    // ---- running source text -------------------------------------------------------------------------------

    /// Parse and run `src`, one top-level list at a time. Returns the status of the last one (2 after a syntax error).
    pub fn runString(sh: *Shell, src: []const u8) u8 {
        var arena = std.heap.ArenaAllocator.init(sh.gpa);
        defer arena.deinit();
        var p = parser.Parser.init(arena.allocator(), src);
        while (true) {
            const node = p.parseTop() catch |e| {
                switch (e) {
                    error.Incomplete => sys.err("zish: syntax error: unexpected end of input\n", .{}),
                    error.Syntax => sys.err("zish: syntax error: {s}\n", .{if (p.msg.len > 0) p.msg else "unexpected token"}),
                    error.OutOfMemory => sys.err("zish: out of memory\n", .{}),
                }
                sh.status = 2;
                return 2;
            } orelse break;
            sh.status = sh.exec(arena.allocator(), node, false);
        }
        return sh.status;
    }

    // ---- execution -----------------------------------------------------------------------------------------

    pub fn exec(sh: *Shell, a: Allocator, node: *Node, in_child: bool) u8 {
        switch (node.*) {
            .simple => return sh.execSimple(a, node, in_child),
            .pipeline => |pl| return sh.execPipeline(a, pl.cmds, pl.negate, ""),
            .andor => |ao| {
                var st = sh.exec(a, ao.first, false);
                sh.status = st;
                for (ao.rest) |r| {
                    if (sh.break_levels > 0) break;
                    if ((r.is_and and st == 0) or (!r.is_and and st != 0)) {
                        st = sh.exec(a, r.node, false);
                        sh.status = st;
                    }
                }
                return st;
            },
            .list => |items| {
                var st: u8 = sh.status;
                for (items) |it| {
                    sh.cur_text = it.text;
                    if (it.bg) {
                        st = sh.startBackground(a, it.node, it.text);
                    } else {
                        st = sh.execTop(a, it.node, it.text);
                    }
                    sh.status = st;
                    if (sh.break_levels > 0) break;
                }
                return st;
            },
            .if_ => |n| {
                for (n.conds, 0..) |c, k| {
                    if (sh.exec(a, c, false) == 0) return sh.exec(a, n.bodies[k], false);
                }
                if (n.else_body) |e| return sh.exec(a, e, false);
                return 0;
            },
            .loop => |n| return sh.execLoop(a, n.cond, n.body, n.until),
            .for_ => |n| {
                var words: []const []const u8 = sh.params;
                if (n.words) |ws| {
                    var all: std.ArrayList([]const u8) = .empty;
                    for (ws) |w| {
                        const fs = expand.expandFields(sh, a, w) catch return 1;
                        all.appendSlice(a, fs) catch return 1;
                    }
                    words = all.items;
                }
                var st: u8 = 0;
                sh.loop_depth += 1;
                defer sh.loop_depth -= 1;
                for (words) |w| {
                    sh.setVar(n.name, w, false);
                    st = sh.exec(a, n.body, false);
                    if (sh.loopControl()) break;
                }
                return st;
            },
            .group => |g| return sh.exec(a, g, in_child),
            .subshell => |body| return sh.runInSubshell(a, body),
            .redirected => |r| {
                var saved: std.ArrayList([2]i32) = .empty;
                if (!sh.applyRedirs(a, r.redirs, &saved)) {
                    sh.restoreFds(saved.items);
                    return 2;
                }
                const st = sh.exec(a, r.inner, in_child);
                sh.restoreFds(saved.items);
                return st;
            },
        }
    }

    /// After a loop body ran: true when the loop must stop (break, or a continue that targets an outer loop).
    fn loopControl(sh: *Shell) bool {
        if (sh.break_levels == 0) return false;
        sh.break_levels -= 1;
        if (sh.break_levels == 0) return !sh.is_continue; // `continue` of this loop: go on
        return true; // the control flow goes on to an outer loop
    }

    fn execLoop(sh: *Shell, a: Allocator, cond: *Node, body: *Node, until: bool) u8 {
        var st: u8 = 0;
        sh.loop_depth += 1;
        defer sh.loop_depth -= 1;
        while (true) {
            const c = sh.exec(a, cond, false);
            if ((c == 0) == until) break;
            st = sh.exec(a, body, false);
            if (sh.loopControl()) break;
        }
        return st;
    }

    /// One item of a top-level list: a command or a pipeline, run in the foreground.
    fn execTop(sh: *Shell, a: Allocator, node: *Node, text: []const u8) u8 {
        switch (node.*) {
            .pipeline => |pl| return sh.execPipeline(a, pl.cmds, pl.negate, text),
            else => return sh.exec(a, node, false),
        }
    }

    // ---- simple commands -----------------------------------------------------------------------------------

    fn prepare(sh: *Shell, a: Allocator, node: *Node) ?Prepared {
        const s = node.simple;
        var argv: std.ArrayList([]const u8) = .empty;
        sh.cmdsub_ran = false;
        for (s.words) |w| {
            const fs = expand.expandFields(sh, a, w) catch return null;
            argv.appendSlice(a, fs) catch return null;
        }
        var assigns: std.ArrayList([2][]const u8) = .empty;
        for (s.assigns) |asg| {
            const v = expand.expandSingle(sh, a, asg.value) catch return null;
            assigns.append(a, .{ asg.name, v }) catch return null;
        }
        return .{ .argv = argv.items, .assigns = assigns.items, .redirs = s.redirs };
    }

    fn execSimple(sh: *Shell, a: Allocator, node: *Node, in_child: bool) u8 {
        const prep = sh.prepare(a, node) orelse return 1;
        if (prep.argv.len == 0) {
            // only assignments and/or redirections: the assignments stay, the redirections are performed and undone
            var saved: std.ArrayList([2]i32) = .empty;
            const ok = sh.applyRedirs(a, prep.redirs, &saved);
            sh.restoreFds(saved.items);
            if (!ok) return 2;
            for (prep.assigns) |asg| sh.setVar(asg[0], asg[1], false);
            return if (sh.cmdsub_ran) sh.cmdsub_status else 0;
        }
        if (builtins.isBuiltin(prep.argv[0])) {
            var saved: std.ArrayList([2]i32) = .empty;
            if (!sh.applyRedirs(a, prep.redirs, &saved)) {
                sh.restoreFds(saved.items);
                return 2;
            }
            // assignments before a builtin last for that builtin only
            var old: std.ArrayList(?[]const u8) = .empty;
            for (prep.assigns) |asg| {
                old.append(a, if (sh.getVar(asg[0])) |v| a.dupe(u8, v) catch null else null) catch {};
                sh.setVar(asg[0], asg[1], false);
            }
            const st = builtins.run(sh, a, prep.argv);
            for (prep.assigns, 0..) |asg, k| {
                if (k < old.items.len) if (old.items[k]) |v| sh.setVar(asg[0], v, false) else sh.unsetVar(asg[0]);
            }
            sh.restoreFds(saved.items);
            return st;
        }
        if (in_child) sh.execExternal(a, prep); // does not return
        // a single external command: a foreground job of one process
        const pid = sys.fork() catch {
            sys.err("zish: cannot fork\n", .{});
            return 1;
        };
        if (pid == 0) {
            sh.childSetup(0);
            sh.execExternal(a, prep);
        }
        if (sh.interactive) sys.setpgid(pid, pid);
        return sh.waitForeground(&[_]i32{pid}, pid, sh.cur_text);
    }

    pub fn findInPath(sh: *Shell, a: Allocator, name: []const u8) ?[]const u8 {
        if (std.mem.indexOfScalar(u8, name, '/') != null) {
            const z = a.dupeSentinel(u8, name, 0) catch return null;
            return if (sys.accessExec(z) and !sys.isDir(z)) name else null;
        }
        var dirs = std.mem.splitScalar(u8, sh.getVar("PATH") orelse "/usr/bin:/bin", ':');
        while (dirs.next()) |dir| {
            const full = std.fmt.allocPrintSentinel(a, "{s}/{s}", .{ if (dir.len == 0) "." else dir, name }, 0) catch return null;
            if (sys.accessExec(full) and !sys.isDir(full)) return full;
        }
        return null;
    }

    /// Run an external command as a foreground job (used by `command`).
    pub fn runExternal(sh: *Shell, a: Allocator, prep: Prepared) u8 {
        const pid = sys.fork() catch return 1;
        if (pid == 0) {
            sh.childSetup(0);
            sh.execExternal(a, prep);
        }
        if (sh.interactive) sys.setpgid(pid, pid);
        return sh.waitForeground(&[_]i32{pid}, pid, sh.cur_text);
    }

    pub fn execExternalPublic(sh: *Shell, a: Allocator, prep: Prepared) noreturn {
        sh.execExternal(a, prep);
    }

    /// In a child process: apply redirections, build the environment, search PATH, execve. Never returns.
    fn execExternal(sh: *Shell, a: Allocator, prep: Prepared) noreturn {
        var saved: std.ArrayList([2]i32) = .empty;
        if (!sh.applyRedirs(a, prep.redirs, &saved)) sys.exit(2);
        const envp = sh.buildEnv(a, prep.assigns) catch sys.exit(1);
        const argv = a.alloc(?[*:0]const u8, prep.argv.len + 1) catch sys.exit(1);
        for (prep.argv, 0..) |s, k| argv[k] = (a.dupeSentinel(u8, s, 0) catch sys.exit(1)).ptr;
        argv[prep.argv.len] = null;
        const name = prep.argv[0];
        var code: u8 = 127;
        if (std.mem.indexOfScalar(u8, name, '/') != null) {
            const z = a.dupeSentinel(u8, name, 0) catch sys.exit(1);
            const e = sys.errno(linux.execve(z.ptr, @ptrCast(argv.ptr), @ptrCast(envp.ptr)));
            if (e == .NOEXEC) sh.runAsScript(a, z, prep.argv, envp);
            code = execFailure(name, e);
            sys.exit(code);
        }
        const path = blk: {
            for (prep.assigns) |asg| if (std.mem.eql(u8, asg[0], "PATH")) break :blk asg[1];
            break :blk sh.getVar("PATH") orelse "/usr/bin:/bin";
        };
        var found_denied = false;
        var dirs = std.mem.splitScalar(u8, path, ':');
        while (dirs.next()) |dir| {
            const full = std.fmt.allocPrintSentinel(a, "{s}/{s}", .{ if (dir.len == 0) "." else dir, name }, 0) catch sys.exit(1);
            if (sys.isDir(full)) continue;
            const e = sys.errno(linux.execve(full.ptr, @ptrCast(argv.ptr), @ptrCast(envp.ptr)));
            switch (e) {
                .NOENT, .NOTDIR => {},
                .NOEXEC => sh.runAsScript(a, full, prep.argv, envp),
                .ACCES => found_denied = true,
                else => sys.exit(execFailure(name, e)),
            }
        }
        if (found_denied) {
            sys.err("zish: {s}: Permission denied\n", .{name});
            sys.exit(126);
        }
        sys.err("zish: {s}: not found\n", .{name});
        sys.exit(127);
    }

    /// A file that is not a binary and has no #! line: run it as a shell script, as every shell does (execve said ENOEXEC).
    fn runAsScript(sh: *Shell, a: Allocator, path: [:0]const u8, argv: []const []const u8, envp: [:null]const ?[*:0]const u8) noreturn {
        _ = sh;
        const av = a.alloc(?[*:0]const u8, argv.len + 2) catch sys.exit(126);
        av[0] = "zish";
        av[1] = path.ptr;
        for (argv[1..], 0..) |s, k| av[k + 2] = (a.dupeSentinel(u8, s, 0) catch sys.exit(126)).ptr;
        av[argv.len + 1] = null;
        _ = linux.execve("/proc/self/exe", @ptrCast(av.ptr), @ptrCast(envp.ptr));
        sys.exit(126);
    }

    fn execFailure(name: []const u8, e: sys.E) u8 {
        sys.err("zish: {s}: {s}\n", .{ name, sys.strerror(e) });
        return if (e == .NOENT) 127 else 126;
    }

    fn buildEnv(sh: *Shell, a: Allocator, assigns: []const [2][]const u8) ![:null]const ?[*:0]const u8 {
        var list: std.ArrayList(?[*:0]const u8) = .empty;
        var it = sh.vars.iterator();
        while (it.next()) |e| {
            if (!e.value_ptr.exported) continue;
            var overridden = false;
            for (assigns) |asg| if (std.mem.eql(u8, asg[0], e.key_ptr.*)) {
                overridden = true;
            };
            if (overridden) continue;
            try list.append(a, (try std.fmt.allocPrintSentinel(a, "{s}={s}", .{ e.key_ptr.*, e.value_ptr.value }, 0)).ptr);
        }
        for (assigns) |asg| try list.append(a, (try std.fmt.allocPrintSentinel(a, "{s}={s}", .{ asg[0], asg[1] }, 0)).ptr);
        return try list.toOwnedSliceSentinel(a, null);
    }

    // ---- redirections --------------------------------------------------------------------------------------

    /// Perform the redirections in order. With `saved`, remember each descriptor that was replaced so `restoreFds` can undo it.
    pub fn applyRedirs(sh: *Shell, a: Allocator, redirs: []const parser.Redir, saved: *std.ArrayList([2]i32)) bool {
        for (redirs) |r| {
            const target = expand.expandSingle(sh, a, r.target) catch return false;
            const fd: i32 = r.fd;
            // save the old descriptor first (or note that it was closed)
            const keep: i32 = sys.saveFd(fd) orelse -1;
            saved.append(a, .{ fd, keep }) catch return false;
            switch (r.op) {
                .in, .out, .append => {
                    const z = a.dupeSentinel(u8, target, 0) catch return false;
                    const rc = sys.open(z, switch (r.op) {
                        .in => .read,
                        .out => .write,
                        else => .append,
                    });
                    const e = sys.errno(rc);
                    if (e != .SUCCESS) {
                        sys.err("zish: cannot {s} {s}: {s}\n", .{ if (r.op == .in) "open" else "create", target, sys.strerror(e) });
                        return false;
                    }
                    const nfd: i32 = @intCast(rc);
                    if (nfd != fd) {
                        _ = sys.dup2(nfd, fd);
                        sys.close(nfd);
                    } else _ = sys.dup2(nfd, fd);
                },
                .dup_in, .dup_out => {
                    if (std.mem.eql(u8, target, "-")) {
                        sys.close(fd);
                    } else {
                        const n = std.fmt.parseInt(i32, target, 10) catch {
                            sys.err("zish: {s}: bad file descriptor\n", .{target});
                            return false;
                        };
                        if (!sys.dup2(n, fd)) {
                            sys.err("zish: {d}: Bad file descriptor\n", .{n});
                            return false;
                        }
                    }
                },
            }
        }
        return true;
    }

    pub fn restoreFds(sh: *Shell, saved: []const [2]i32) void {
        _ = sh;
        var k = saved.len;
        while (k > 0) {
            k -= 1;
            const fd = saved[k][0];
            const keep = saved[k][1];
            if (keep >= 0) {
                _ = sys.dup2(keep, fd);
                sys.close(keep);
            } else sys.close(fd);
        }
    }

    // ---- processes, pipelines and jobs ---------------------------------------------------------------------

    /// In a freshly forked child: the signals the interactive shell ignores go back to their defaults, and the child joins `pgid`.
    pub fn childSetup(sh: *Shell, pgid: i32) void {
        // Zig's start-up installs a do-nothing SIGPIPE handler (so a write fails with EPIPE). exec resets handlers, but a child that
        // keeps running shell code (a builtin, a loop in a pipeline stage) would see EPIPE forever instead of dying: restore the default.
        sys.setSignal(.PIPE, .default);
        if (sh.interactive) {
            for ([_]linux.SIG{ .INT, .QUIT, .TSTP, .TTIN, .TTOU }) |s| sys.setSignal(s, .default);
            sys.setpgid(0, pgid);
        }
    }

    fn execPipeline(sh: *Shell, a: Allocator, cmds: []*Node, negate: bool, text: []const u8) u8 {
        var st: u8 = undefined;
        if (cmds.len == 1) {
            st = sh.exec(a, cmds[0], false);
        } else {
            st = sh.runPipe(a, cmds, text);
        }
        if (negate) st = if (st == 0) 1 else 0;
        return st;
    }

    fn runPipe(sh: *Shell, a: Allocator, cmds: []*Node, text: []const u8) u8 {
        var pids: std.ArrayList(i32) = .empty;
        var pgid: i32 = 0;
        var prev_read: i32 = -1;
        for (cmds, 0..) |cmd, k| {
            const last = k == cmds.len - 1;
            var fds: [2]i32 = .{ -1, -1 };
            if (!last) fds = sys.pipe() catch {
                sys.err("zish: cannot create a pipe\n", .{});
                return 1;
            };
            const pid = sys.fork() catch {
                sys.err("zish: cannot fork\n", .{});
                return 1;
            };
            if (pid == 0) {
                sh.childSetup(pgid);
                if (prev_read >= 0) _ = sys.dup2(prev_read, 0);
                if (!last) _ = sys.dup2(fds[1], 1);
                if (prev_read >= 0) sys.close(prev_read);
                if (!last) {
                    sys.close(fds[0]);
                    sys.close(fds[1]);
                }
                sh.jobs = .empty;
                const st = sh.exec(a, cmd, true);
                sys.exit(st);
            }
            if (pgid == 0) pgid = pid;
            if (sh.interactive) sys.setpgid(pid, pgid);
            pids.append(a, pid) catch {};
            if (prev_read >= 0) sys.close(prev_read);
            if (!last) {
                sys.close(fds[1]);
                prev_read = fds[0];
            }
        }
        return sh.waitForeground(pids.items, pgid, text);
    }

    pub fn statusOf(w: u32) u8 {
        return statusOfStatic(w);
    }

    /// Wait for a foreground process group; give it the terminal while it runs when the shell is interactive.
    fn waitForeground(sh: *Shell, pids: []const i32, pgid: i32, text: []const u8) u8 {
        if (sh.interactive) sys.tcsetpgrp(0, pgid);
        var st: u8 = 0;
        var stopped = false;
        for (pids) |pid| {
            while (true) {
                const w = sys.wait(pid, if (sh.interactive) linux.W.UNTRACED else 0) orelse break;
                if (linux.W.IFSTOPPED(w.status)) {
                    stopped = true;
                    st = 128 + @as(u8, @intCast(@intFromEnum(linux.W.STOPSIG(w.status))));
                    break;
                }
                if (!(bugIs("first_status") and pid != pids[0])) st = statusOf(w.status); // the bug: the pipeline's status is the FIRST command's
                if (linux.W.IFSIGNALED(w.status) and sh.interactive) {
                    const sig = linux.W.TERMSIG(w.status);
                    if (sig == .INT and pid == pids[pids.len - 1]) sys.out("\n", .{}); // the ^C line, as in a terminal session
                }
                break;
            }
        }
        if (sh.interactive) sys.tcsetpgrp(0, sh.shell_pgid);
        if (stopped) {
            const id = sh.addJob(pgid, pids, st, text, false, .stopped);
            sys.err("\n[{d}]+  Stopped  {s}\n", .{ id, text });
        }
        return st;
    }

    fn addJob(sh: *Shell, pgid: i32, pids: []const i32, st: u8, text: []const u8, bg: bool, state: JobState) u32 {
        const id = sh.next_job;
        sh.next_job += 1;
        const owned = sh.gpa.dupe(i32, pids) catch return 0;
        sh.jobs.append(sh.gpa, .{
            .id = id,
            .pgid = pgid,
            .pid = if (pids.len > 0) pids[pids.len - 1] else 0,
            .pids = owned,
            .state = state,
            .status = st,
            .text = sh.gpa.dupe(u8, text) catch "",
            .background = bg,
        }) catch {};
        return id;
    }

    fn startBackground(sh: *Shell, a: Allocator, node: *Node, text: []const u8) u8 {
        const pid = sys.fork() catch {
            sys.err("zish: cannot fork\n", .{});
            return 1;
        };
        if (pid == 0) {
            sh.childSetup(0);
            if (!sh.interactive) { // POSIX: an asynchronous command's standard input is /dev/null unless redirected
                const rc = sys.open("/dev/null", .read);
                if (sys.errno(rc) == .SUCCESS) {
                    _ = sys.dup2(@intCast(rc), 0);
                    sys.close(@intCast(rc));
                }
            }
            sh.jobs = .empty;
            const st = sh.exec(a, node, true);
            sys.exit(st);
        }
        if (sh.interactive) sys.setpgid(pid, pid);
        sh.last_bg = pid;
        const id = sh.addJob(pid, &[_]i32{pid}, 0, text, true, .running);
        if (sh.interactive) sys.err("[{d}] {d}\n", .{ id, pid });
        return 0;
    }

    fn runInSubshell(sh: *Shell, a: Allocator, body: *Node) u8 {
        const pid = sys.fork() catch return 1;
        if (pid == 0) {
            sh.childSetup(0);
            sh.jobs = .empty;
            const st = sh.exec(a, body, true);
            sys.exit(st);
        }
        if (sh.interactive) sys.setpgid(pid, pid);
        return sh.waitForeground(&[_]i32{pid}, pid, "( ... )");
    }

    /// Interactive shells, before each prompt: collect finished background jobs and report them.
    pub fn reapJobs(sh: *Shell) void {
        var k: usize = 0;
        while (k < sh.jobs.items.len) {
            const j = &sh.jobs.items[k];
            if (j.state == .running) {
                if (sys.wait(j.pid, linux.W.NOHANG | linux.W.UNTRACED)) |w| {
                    if (linux.W.IFSTOPPED(w.status)) {
                        j.state = .stopped;
                    } else {
                        j.state = .done;
                        j.status = statusOf(w.status);
                    }
                }
            }
            if (j.state == .done) {
                if (j.background and sh.interactive) {
                    if (j.status == 0) sys.err("[{d}]+  Done  {s}\n", .{ j.id, j.text }) else sys.err("[{d}]+  Exit {d}  {s}\n", .{ j.id, j.status, j.text });
                }
                sh.gpa.free(j.pids);
                sh.gpa.free(j.text);
                _ = sh.jobs.orderedRemove(k);
                continue;
            }
            k += 1;
        }
        if (sh.jobs.items.len == 0) sh.next_job = 1;
    }

    /// An interactive shell that exits sends SIGHUP (and SIGCONT, so stopped jobs can die) to the jobs it leaves behind.
    pub fn hangupJobs(sh: *Shell) void {
        if (!sh.interactive) return;
        for (sh.jobs.items) |j| {
            _ = sys.kill(-j.pgid, .HUP);
            _ = sys.kill(-j.pgid, .CONT);
        }
    }

    pub fn findJob(sh: *Shell, spec: ?[]const u8) ?*Job {
        if (sh.jobs.items.len == 0) return null;
        if (spec) |s| {
            if (s.len > 1 and s[0] == '%') {
                const n = std.fmt.parseInt(u32, s[1..], 10) catch return null;
                for (sh.jobs.items) |*j| if (j.id == n) return j;
                return null;
            }
            const pid = std.fmt.parseInt(i32, s, 10) catch return null;
            for (sh.jobs.items) |*j| if (j.pid == pid or j.pgid == pid) return j;
            return null;
        }
        return &sh.jobs.items[sh.jobs.items.len - 1];
    }

    /// Continue a job in the foreground and wait for it.
    pub fn foreground(sh: *Shell, j: *Job) u8 {
        const pgid = j.pgid;
        const pid = j.pid;
        const id = j.id;
        sys.err("{s}\n", .{j.text});
        if (sh.interactive) sys.tcsetpgrp(0, pgid);
        if (j.state == .stopped) _ = sys.kill(-pgid, .CONT);
        j.state = .running;
        j.background = false;
        var st: u8 = 0;
        var stopped = false;
        while (true) {
            const w = sys.wait(pid, if (sh.interactive) linux.W.UNTRACED else 0) orelse break;
            if (linux.W.IFSTOPPED(w.status)) {
                stopped = true;
                st = 128 + @as(u8, @intCast(@intFromEnum(linux.W.STOPSIG(w.status))));
            } else {
                st = statusOf(w.status);
                if (linux.W.IFSIGNALED(w.status) and linux.W.TERMSIG(w.status) == .INT) sys.out("\n", .{});
            }
            break;
        }
        if (sh.interactive) sys.tcsetpgrp(0, sh.shell_pgid);
        for (sh.jobs.items, 0..) |*q, k| if (q.id == id) {
            if (stopped) {
                q.state = .stopped;
                sys.err("\n[{d}]+  Stopped  {s}\n", .{ id, q.text });
            } else {
                _ = sh.jobs.orderedRemove(k);
            }
            break;
        };
        return st;
    }
};

fn statusOfStatic(w: u32) u8 {
    if (linux.W.IFEXITED(w)) return linux.W.EXITSTATUS(w);
    if (linux.W.IFSIGNALED(w)) return 128 + @as(u8, @intCast(@intFromEnum(linux.W.TERMSIG(w))));
    return 1;
}

// ---- arithmetic: $(( ... )) -----------------------------------------------------------------------------------

/// Integer arithmetic for `$((...))`: + - * / % ( ), unary minus and plus, comparison operators, and variable names.
pub fn arith(sh: *Shell, text: []const u8) !i64 {
    var p: ArithParser = .{ .sh = sh, .s = text };
    const v = try p.expr();
    p.skip();
    if (p.i != p.s.len) return error.Syntax;
    return v;
}

const ArithParser = struct {
    sh: *Shell,
    s: []const u8,
    i: usize = 0,

    fn skip(p: *ArithParser) void {
        while (p.i < p.s.len and (p.s[p.i] == ' ' or p.s[p.i] == '\t' or p.s[p.i] == '\n')) p.i += 1;
    }

    fn expr(p: *ArithParser) error{ Syntax, DivideByZero }!i64 {
        var v = try p.sum();
        while (true) {
            p.skip();
            const rest = p.s[p.i..];
            const ops = [_][]const u8{ "<=", ">=", "==", "!=", "<", ">" };
            var matched: ?[]const u8 = null;
            for (ops) |o| if (std.mem.startsWith(u8, rest, o)) {
                matched = o;
                break;
            };
            const o = matched orelse return v;
            p.i += o.len;
            const r = try p.sum();
            v = @intFromBool(if (std.mem.eql(u8, o, "<=")) v <= r else if (std.mem.eql(u8, o, ">=")) v >= r else if (std.mem.eql(u8, o, "==")) v == r else if (std.mem.eql(u8, o, "!=")) v != r else if (std.mem.eql(u8, o, "<")) v < r else v > r);
        }
    }

    fn sum(p: *ArithParser) error{ Syntax, DivideByZero }!i64 {
        var v = try p.term();
        while (true) {
            p.skip();
            if (p.i < p.s.len and (p.s[p.i] == '+' or p.s[p.i] == '-')) {
                const op = p.s[p.i];
                p.i += 1;
                const r = try p.term();
                v = if (op == '+') v +% r else v -% r;
            } else return v;
        }
    }

    fn term(p: *ArithParser) error{ Syntax, DivideByZero }!i64 {
        var v = try p.unary();
        while (true) {
            p.skip();
            if (p.i < p.s.len and (p.s[p.i] == '*' or p.s[p.i] == '/' or p.s[p.i] == '%')) {
                const op = p.s[p.i];
                p.i += 1;
                const r = try p.unary();
                if (op == '*') v = v *% r else {
                    if (r == 0) return error.DivideByZero;
                    v = if (op == '/') @divTrunc(v, r) else @rem(v, r);
                }
            } else return v;
        }
    }

    fn unary(p: *ArithParser) error{ Syntax, DivideByZero }!i64 {
        p.skip();
        if (p.i >= p.s.len) return error.Syntax;
        const c = p.s[p.i];
        if (c == '-') {
            p.i += 1;
            return -%(try p.unary());
        }
        if (c == '+') {
            p.i += 1;
            return p.unary();
        }
        if (c == '(') {
            p.i += 1;
            const v = try p.expr();
            p.skip();
            if (p.i >= p.s.len or p.s[p.i] != ')') return error.Syntax;
            p.i += 1;
            return v;
        }
        if (std.ascii.isDigit(c)) {
            const b = p.i;
            while (p.i < p.s.len and std.ascii.isDigit(p.s[p.i])) p.i += 1;
            return std.fmt.parseInt(i64, p.s[b..p.i], 10) catch error.Syntax;
        }
        if (std.ascii.isAlphabetic(c) or c == '_') {
            const b = p.i;
            while (p.i < p.s.len and (std.ascii.isAlphanumeric(p.s[p.i]) or p.s[p.i] == '_')) p.i += 1;
            const v = p.sh.getVar(p.s[b..p.i]) orelse "0";
            return std.fmt.parseInt(i64, v, 10) catch 0;
        }
        return error.Syntax;
    }
};

test "arithmetic" {
    var sh = try Shell.init(std.testing.allocator, &[_:null]?[*:0]const u8{});
    defer sh.deinit();
    try std.testing.expectEqual(@as(i64, 7), try arith(&sh, "1 + 2 * 3"));
    try std.testing.expectEqual(@as(i64, 9), try arith(&sh, "(1 + 2) * 3"));
    try std.testing.expectEqual(@as(i64, -3), try arith(&sh, "-7 / 2 + 0 - 0"));
    try std.testing.expectEqual(@as(i64, 1), try arith(&sh, "3 > 2"));
    try std.testing.expectError(error.Syntax, arith(&sh, "1 +"));
}
