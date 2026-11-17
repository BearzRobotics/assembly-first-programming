const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.option(std.builtin.Optimize, "optimize", "optimization mode (default: safe)") orelse .safe;
    // -Dbug=NAME builds a deliberately broken copy (zu-broken): the differential tests must reject it (§21.12)
    const bug = b.option([]const u8, "bug", "build the broken variant NAME (head_off_by_one, sort_unstable, cut_skip_last)") orelse "";

    const opts = b.addOptions();
    opts.addOption([]const u8, "bug", bug);

    const mod = b.createModule(.{
        .root_source_file = b.path("src/zu.zig"),
        .target = target,
        .optimize = optimize,
    });
    mod.addOptions("config", opts);
    const exe = b.addExecutable(.{ .name = if (bug.len == 0) "zu" else "zu-broken", .root_module = mod });
    b.installArtifact(exe);

    const tests = b.addTest(.{ .root_module = mod });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}
