//! Exercise 5: an LD_PRELOAD library that counts calls to greet() and reports the number when the program exits.
//! Build: zig build-lib -dynamic -lc -femit-bin=libcount.so ex5-count.zig
const std = @import("std");
const linux = std.os.linux;

const Config = extern struct { verbosity: u32 };
const GreetFn = *const fn (*const Config, [*]u8, usize, [*:0]const u8) callconv(.c) usize;
extern "c" fn dlsym(handle: ?*anyopaque, name: [*:0]const u8) ?*anyopaque;
const RTLD_NEXT: ?*anyopaque = @ptrFromInt(std.math.maxInt(usize));

var calls: u32 = 0;

pub export fn greet(cfg: *const Config, buf: [*]u8, len: usize, name: [*:0]const u8) callconv(.c) usize {
    calls += 1;
    const real: GreetFn = @ptrCast(@alignCast(dlsym(RTLD_NEXT, "greet") orelse return 0));
    return real(cfg, buf, len, name);
}

fn report() callconv(.c) void {
    var b: [64]u8 = undefined;
    const s = std.fmt.bufPrint(&b, "count: greet() was called {d} time(s)\n", .{calls}) catch return;
    _ = linux.write(2, s.ptr, s.len);
}

export const fini_entry: *const fn () callconv(.c) void linksection(".fini_array") = &report;
