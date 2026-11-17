//! libgreet: a small shared library with a C ABI, written in Zig.  No libc: it writes with raw system calls, so it has
//! no dependencies of its own (readelf -d shows no NEEDED entry).  Build option `abi` picks version 1 or 2 of the interface.
const std = @import("std");
const linux = std.os.linux;
const options = @import("options");

/// An exported data object: callers reach it through the GOT (a GLOB_DAT relocation), not through the PLT.
pub export var greet_calls: u32 = 0;

pub export fn greet_version() callconv(.c) u32 {
    return options.abi;
}

/// Version 1 of the interface passes a Config of one field; version 2 added a second field.
pub const Config = if (options.abi == 1)
    extern struct { verbosity: u32 }
else
    extern struct { verbosity: u32, flags: u32 };

/// Write "hello, NAME" (and, in version 2, the flags) into buf; returns the length written.
pub export fn greet(cfg: *const Config, buf: [*]u8, len: usize, name: [*:0]const u8) callconv(.c) usize {
    greet_calls += 1;
    const out = buf[0..len];
    const n = name_len(name);
    var w: std.Io.Writer = .fixed(out);
    if (options.abi == 1) {
        w.print("hello, {s} (verbosity {d})", .{ name[0..n], cfg.verbosity }) catch {};
    } else {
        w.print("hello, {s} (verbosity {d}, flags 0x{x})", .{ name[0..n], cfg.verbosity, cfg.flags }) catch {};
    }
    return w.end;
}

fn name_len(s: [*:0]const u8) usize {
    var n: usize = 0;
    while (s[n] != 0) n += 1;
    return n;
}

fn say(comptime msg: []const u8) void {
    _ = linux.write(2, msg.ptr, msg.len);
}

fn ctor() callconv(.c) void {
    say("libgreet: constructor (runs when the library is loaded)\n");
}

fn dtor() callconv(.c) void {
    say("libgreet: destructor (runs when the library is unloaded or the program exits)\n");
}

// The dynamic loader runs every function listed in the .init_array section after it has relocated the library, and every
// function in .fini_array when the library is unloaded.  Putting a pointer in those sections is all a constructor is.
export const ctor_entry: *const fn () callconv(.c) void linksection(".init_array") = &ctor;
export const dtor_entry: *const fn () callconv(.c) void linksection(".fini_array") = &dtor;
