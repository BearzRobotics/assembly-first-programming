const std = @import("std");

const programs = [_][]const u8{ "pipes", "pipeline", "fifo", "unixsock", "fdpass", "shm", "mq", "signals", "sync", "bench", "workq" };

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_step = b.step("test", "Run the unit tests");

    for (programs) |name| {
        const mod = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/{s}.zig", .{name})),
            .target = target,
            // the benchmark is only meaningful with optimization on
            .optimize = if (std.mem.eql(u8, name, "bench")) .ReleaseSafe else optimize,
        });
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = mod }));
        const t = b.addTest(.{ .root_module = mod });
        test_step.dependOn(&b.addRunArtifact(t).step);
    }
}
