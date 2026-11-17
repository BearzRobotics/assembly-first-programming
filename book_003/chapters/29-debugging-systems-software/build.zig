const std = @import("std");

// Every program of the chapter is src/NAME.zig. `zig build` builds Debug; the chapter also builds ReleaseSafe and ReleaseFast
// copies of `fault` with `zig build -Doptimize=ReleaseSafe --prefix out/safe` (see the Makefile).
const programs = [_][]const u8{ "fault", "stall", "tsan_race", "crashy", "hang" };

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const tsan = b.option(bool, "tsan", "build with ThreadSanitizer") orelse false;
    for (programs) |name| {
        if (std.mem.eql(u8, name, "tsan_race") and !tsan) continue;
        const mod = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/{s}.zig", .{name})),
            .target = target,
            .optimize = optimize,
            .link_libc = tsan,
            .sanitize_thread = tsan,
        });
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = mod }));
    }
}
