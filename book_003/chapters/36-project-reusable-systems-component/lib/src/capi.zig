//! The C interface: the functions of include/ztimer.h, exported with the C calling convention.  Every function here is a thin
//! wrapper: it checks what C can get wrong (a null pointer, a misaligned buffer), calls the Zig core, and turns the error into a
//! number.  The numbers and the handle's layout are part of the ABI (section 36.7 of the chapter): they never change in a 1.x release.
const std = @import("std");
const config = @import("config");
const core = @import("ztimer.zig");

pub const ABI_MAJOR: u32 = 1;
pub const ABI_MINOR: u32 = 0;

const OK: c_int = 0;
const ERR_FULL: c_int = -1;
const ERR_ARG: c_int = -2;
const ERR_STALE: c_int = -3;
const ERR_EMPTY: c_int = -4;

fn code(e: core.Error) c_int {
    return switch (e) {
        error.Full => ERR_FULL,
        error.BadArgument => ERR_ARG,
        error.Stale => ERR_STALE,
        error.Empty => ERR_EMPTY,
    };
}

export fn ztimer_abi_version() callconv(.c) u32 {
    return ABI_MAJOR << 16 | ABI_MINOR;
}

export fn ztimer_memory_size(capacity: u32) callconv(.c) usize {
    return core.Timers.memory_size(capacity);
}

export fn ztimer_init(mem: ?*anyopaque, mem_len: usize, capacity: u32) callconv(.c) ?*core.Timers {
    const m = mem orelse return null;
    if (@intFromPtr(m) % 8 != 0) return null;
    const bytes: [*]align(8) u8 = @ptrCast(@alignCast(m));
    return core.Timers.init(bytes[0..mem_len], capacity) catch null;
}

export fn ztimer_add(t: ?*core.Timers, deadline_ns: u64, user: ?*anyopaque, out: ?*core.Handle) callconv(.c) c_int {
    const timers = t orelse return ERR_ARG;
    if (config.fault == .require_out and out == null) return ERR_ARG; // the control library: the first version of this function did this
    const h = timers.add(deadline_ns, user) catch |e| return code(e);
    if (out) |o| o.* = h; // the handle is optional: a program that never cancels does not need it
    return OK;
}

export fn ztimer_cancel(t: ?*core.Timers, h: core.Handle) callconv(.c) c_int {
    const timers = t orelse return ERR_ARG;
    timers.cancel(h) catch |e| return code(e);
    return OK;
}

export fn ztimer_next_deadline(t: ?*const core.Timers, out: ?*u64) callconv(.c) c_int {
    const timers = t orelse return ERR_ARG;
    const o = out orelse return ERR_ARG;
    o.* = timers.next_deadline() catch |e| return code(e);
    return OK;
}

export fn ztimer_pop_expired(t: ?*core.Timers, now_ns: u64, user_out: ?*?*anyopaque, handle_out: ?*core.Handle) callconv(.c) c_int {
    const timers = t orelse return ERR_ARG;
    const f = timers.pop_expired(now_ns) catch |e| return code(e);
    if (user_out) |u| u.* = f.user;
    if (handle_out) |h| h.* = f.handle;
    return OK;
}

export fn ztimer_count(t: ?*const core.Timers) callconv(.c) u32 {
    const timers = t orelse return 0;
    return timers.count();
}

export fn ztimer_strerror(err: c_int) callconv(.c) [*:0]const u8 {
    return switch (err) {
        OK => "ok",
        ERR_FULL => "the set is full",
        ERR_ARG => "a bad argument",
        ERR_STALE => "the handle is stale (the timer has fired or been cancelled)",
        ERR_EMPTY => "no timer is due",
        else => "unknown error",
    };
}

// The control library `abi_break` exports one function that the header does not declare: an accident that the symbol-list check must catch.
fn leaked() callconv(.c) u32 {
    return 42;
}
comptime {
    if (config.fault == .abi_break) @export(&leaked, .{ .name = "ztimer_internal_leaked" });
}
