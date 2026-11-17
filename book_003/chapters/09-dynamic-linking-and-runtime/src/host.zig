//! A program that uses libgreet the ordinary way: it was linked against it, the dynamic loader finds the library at start-up
//! and the call goes through the PLT.
const std = @import("std");

const Config = extern struct { verbosity: u32, flags: u32 }; // the host's idea of the interface (see section 9.9)
extern fn greet_version() u32;
extern fn greet(cfg: *const Config, buf: [*]u8, len: usize, name: [*:0]const u8) usize;
extern var greet_calls: u32;

pub fn main(init: std.process.Init) !void {
    var obuf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &obuf);
    const o = &w.interface;
    try o.print("the library says its interface version is {d}\n", .{greet_version()});
    var line: [128]u8 = undefined;
    // a buffer of 0xAA bytes with the config at its start: whatever the library reads beyond the fields the host knows about is visible
    var cfgbuf: [16]u8 align(8) = @splat(0xAA);
    const cfg: *Config = @ptrCast(@alignCast(&cfgbuf));
    cfg.verbosity = 3;
    const n = greet(cfg, &line, line.len, "world");
    try o.print("{s}\n", .{line[0..n]});
    try o.print("greet_calls (a variable in the library, read through the GOT): {d}\n", .{greet_calls});
    try o.flush();
}
