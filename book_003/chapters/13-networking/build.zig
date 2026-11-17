const std = @import("std");

const programs = [_][]const u8{ "addr", "boundaries", "echo1", "errors", "framed", "dnsd", "znet" };

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_step = b.step("test", "Run the unit tests");

    for (programs) |name| {
        const mod = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/{s}.zig", .{name})),
            .target = target,
            .optimize = optimize,
        });
        const exe = b.addExecutable(.{ .name = name, .root_module = mod });
        b.installArtifact(exe);
        const t = b.addTest(.{ .root_module = mod });
        test_step.dependOn(&b.addRunArtifact(t).step);
    }
}
