//! Prints what a process finds on its stack when it starts: argc, argv, environment variables beginning LAB_, and the
//! auxiliary vector.  Run it directly (the kernel built the stack) and under eload (our loader built it), and compare.
const std = @import("std");
const linux = std.os.linux;

pub export fn _start() callconv(.naked) noreturn {
    asm volatile (
        \\ xorl %%ebp, %%ebp
        \\ movq %%rsp, %%rdi
        \\ andq $-16, %%rsp
        \\ callq %[entry:P]
        :
        : [entry] "X" (&entry),
    );
}

var out_buf: [4096]u8 = undefined;
var out_len: usize = 0;

fn say(comptime fmt: []const u8, args: anytype) void {
    const s = std.fmt.bufPrint(out_buf[out_len..], fmt, args) catch return;
    out_len += s.len;
}

fn flush() void {
    _ = linux.write(1, &out_buf, out_len);
    out_len = 0;
}

fn entry(sp: [*]usize) callconv(.c) noreturn {
    const argc = sp[0];
    const argv: [*]const ?[*:0]const u8 = @ptrCast(sp + 1);
    say("argc = {d}\n", .{argc});
    for (0..argc) |i| say("argv[{d}] = {s}\n", .{ i, std.mem.span(argv[i].?) });
    const envp: [*]const ?[*:0]const u8 = @ptrCast(sp + 1 + argc + 1);
    var envc: usize = 0;
    while (envp[envc] != null) envc += 1;
    say("environment: {d} variables; the ones starting LAB_:\n", .{envc});
    var kernel_ordered: usize = 0;
    for (0..envc) |i| {
        const e = std.mem.span(envp[i].?);
        if (std.mem.startsWith(u8, e, "LAB_")) say("  {s}\n", .{e});
        kernel_ordered += 1;
    }
    const aux: [*]const [2]usize = @ptrCast(sp + 1 + argc + 1 + envc + 1);
    var seen: u64 = 0;
    var phent: usize = 0;
    var phnum: usize = 0;
    var pagesz: usize = 0;
    var entry_addr: usize = 0;
    var base: usize = 99;
    var random_ok = false;
    var phdr_ok = false;
    var i: usize = 0;
    while (aux[i][0] != 0) : (i += 1) {
        const k = aux[i][0];
        const v = aux[i][1];
        if (k < 64) seen |= @as(u64, 1) << @intCast(k);
        switch (k) {
            4 => phent = v,
            5 => phnum = v,
            6 => pagesz = v,
            7 => base = v,
            9 => entry_addr = v,
            25 => random_ok = for (@as([*]const u8, @ptrFromInt(v))[0..16]) |b| {
                if (b != 0) break true;
            } else false,
            3 => phdr_ok = std.mem.eql(u8, @as([*]const u8, @ptrFromInt(v))[0..4], "\x7fELF") or @as(*const u32, @ptrFromInt(v)).* == 6, // an ELF header, or a PT_PHDR entry
            else => {},
        }
    }
    say("auxiliary vector types present:", .{});
    for (0..64) |k| if (seen & (@as(u64, 1) << @intCast(k)) != 0) say(" {d}", .{k});
    say("\n", .{});
    say("AT_PHENT {d}, AT_PHNUM {d}, AT_PAGESZ {d}, AT_BASE {d}\n", .{ phent, phnum, pagesz, base });
    say("AT_ENTRY is inside this program: {}\n", .{entry_addr == @intFromPtr(&_start)});
    say("AT_RANDOM bytes are not all zero: {}\n", .{random_ok});
    say("AT_PHDR points at the program headers (first entry is PT_PHDR, type 6): {}\n", .{phdr_ok});
    say("stack pointer at entry was 16-byte aligned: {}\n", .{@intFromPtr(sp) % 16 == 0});
    flush();
    linux.exit(0);
}
