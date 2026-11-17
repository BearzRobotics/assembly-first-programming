const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const mod = b.createModule(.{ .root_source_file = b.path("src/bug.zig"), .target = target, .optimize = optimize });
    b.installArtifact(b.addExecutable(.{ .name = "bug", .root_module = mod }));
    // the boot sector is assembled by the Makefile (llvm-mc and ld), not by Zig: 16-bit real-mode code
}
