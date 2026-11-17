const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});

    // the same program in three safety modes: the whole point of §26.2
    const modes = [_]struct { suffix: []const u8, mode: std.builtin.OptimizeMode }{
        .{ .suffix = "debug", .mode = .Debug },
        .{ .suffix = "safe", .mode = .ReleaseSafe },
        .{ .suffix = "fast", .mode = .ReleaseFast },
    };
    for (modes) |m| {
        const exe = b.addExecutable(.{ .name = b.fmt("bugs-{s}", .{m.suffix}), .root_module = b.createModule(.{
            .root_source_file = b.path("src/bugs.zig"),
            .target = target,
            .optimize = m.mode,
        }) });
        b.installArtifact(exe);
    }

    // the other tools: ReleaseSafe so that their own mistakes are caught too
    const tools = [_][]const u8{ "hcheck", "aslr", "capshow", "sandbox", "userns", "serve", "compare", "fuzznotes" };
    for (tools) |name| {
        const exe = b.addExecutable(.{ .name = name, .root_module = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/{s}.zig", .{name})),
            .target = target,
            .optimize = .ReleaseSafe,
        }) });
        b.installArtifact(exe);
    }

    // the same program as a position-independent executable: its code moves too
    const pie = b.addExecutable(.{ .name = "aslr-pie", .root_module = b.createModule(.{
        .root_source_file = b.path("src/aslr.zig"),
        .target = target,
        .optimize = .ReleaseSafe,
        .pic = true,
    }) });
    pie.pie = true;
    b.installArtifact(pie);

    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = .ReleaseSafe,
    }) });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}
