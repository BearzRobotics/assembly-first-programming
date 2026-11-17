//! libshim.so, for LD_PRELOAD: defines symbols that the program and its libraries also define.  The dynamic loader searches
//! LD_PRELOAD libraries first, so every reference to `greet_version` and `greet` now resolves here.  `greet` still reaches the
//! real function through dlsym(RTLD_NEXT, ...): "the next definition after mine in the search order".
const std = @import("std");
const linux = std.os.linux;

const Config = extern struct { verbosity: u32 };
const GreetFn = *const fn (*const Config, [*]u8, usize, [*:0]const u8) callconv(.c) usize;
extern "c" fn dlsym(handle: ?*anyopaque, name: [*:0]const u8) ?*anyopaque;
const RTLD_NEXT: ?*anyopaque = @ptrFromInt(std.math.maxInt(usize)); // (void *) -1

fn say(comptime msg: []const u8) void {
    _ = linux.write(2, msg.ptr, msg.len);
}

pub export fn greet_version() callconv(.c) u32 {
    say("shim: greet_version() was replaced\n");
    return 99;
}

pub export fn greet(cfg: *const Config, buf: [*]u8, len: usize, name: [*:0]const u8) callconv(.c) usize {
    say("shim: greet() called, passing it on\n");
    const real: GreetFn = @ptrCast(@alignCast(dlsym(RTLD_NEXT, "greet") orelse return 0));
    return real(cfg, buf, len, name);
}
