const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.option(std.builtin.Optimize, "optimize", "optimization mode (default: safe)") orelse .safe;
    // -Dbug=NAME builds a deliberately broken shell (zish-broken); the differential test must catch it (§22.12)
    const bug = b.option([]const u8, "bug", "build the broken variant NAME (first_status, unsorted_glob)") orelse "";
    const opts = b.addOptions();
    opts.addOption([]const u8, "bug", bug);
    const mod = b.createModule(.{
        .root_source_file = b.path("src/zish.zig"),
        .target = target,
        .optimize = optimize,
    });
    mod.addOptions("config", opts);
    b.installArtifact(b.addExecutable(.{ .name = if (bug.len == 0) "zish" else "zish-broken", .root_module = mod }));
    const tests = b.addTest(.{ .root_module = mod });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}
