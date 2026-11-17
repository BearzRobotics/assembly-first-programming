//! collision: what happens if the root file does not DECLARE `_start`, but exports one from somewhere else (section 24.2).
comptime {
    @export(&start, .{ .name = "_start" });
}

fn start() callconv(.c) noreturn {
    while (true) {}
}
