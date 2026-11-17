//! mu_rt: the same virtual machine as src/mu.zig, but on OUR runtime (src/rt.zig): no C library, no Zig start-up code, and the
//! heap is Chapter 7's free list over a static buffer.  A language runtime (the collector) running on a system runtime (rt).
const std = @import("std");
const linux = std.os.linux;
const rt = @import("rt");
const vm = @import("vm");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = false }).entry),
    );
}

var source: [1 << 16]u8 = undefined;

fn readFile(path: [:0]const u8) ?[]const u8 {
    const fd = linux.open(path, .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(fd) != .SUCCESS) return null;
    defer _ = linux.close(@intCast(fd));
    var n: usize = 0;
    while (n < source.len) {
        const r = linux.read(@intCast(fd), source[n..].ptr, source.len - n);
        if (linux.errno(r) != .SUCCESS) return null;
        if (r == 0) break;
        n += r;
    }
    return source[0..n];
}

fn main(p: *const rt.Process) u8 {
    var opts: vm.Options = .{};
    var stats = false;
    var path: ?[:0]const u8 = null;
    var i: usize = 1;
    while (p.arg(i)) |a| : (i += 1) {
        if (std.mem.eql(u8, a, "--stats")) {
            stats = true;
        } else if (std.mem.eql(u8, a, "--keep-dead")) {
            opts.keep_dead = true;
        } else if (std.mem.eql(u8, a, "--gc-threshold")) {
            i += 1;
            opts.min_threshold = std.fmt.parseInt(usize, p.arg(i) orelse return 2, 10) catch return 2;
        } else if (std.mem.eql(u8, a, "--bug")) {
            i += 1;
            opts.bug = std.meta.stringToEnum(vm.Bug, p.arg(i) orelse return 2) orelse return 2;
        } else path = a;
    }
    const text = readFile(path orelse return 2) orelse {
        rt.print("cannot read the program\n", .{});
        return 1;
    };
    const gpa = rt.heap();
    const prog = vm.parse(gpa, text) catch |e| {
        rt.print("syntax error: {s}\n", .{@errorName(e)});
        return 1;
    };
    var m = vm.Vm.init(gpa, opts);
    const result = m.run(prog);
    rt.put(m.out.items);
    if (stats) rt.print("collections {d}, allocated {d}, freed {d}, peak live {d}\n", .{ m.stats.collections, m.stats.allocated, m.stats.freed, m.stats.peak_live });
    result catch |e| {
        rt.print("error: {s}\n", .{@errorName(e)});
        return 1;
    };
    return 0;
}
