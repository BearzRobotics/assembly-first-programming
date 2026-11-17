const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    // ReleaseSafe by default: it keeps the safety checks, and unlike Debug it puts constants in .rodata and zeros in .bss (see 6.4).
    // (In Zig 0.17.1 `preferred_optimize_mode` only takes effect with -Drelease, so the default is chosen by hand.)
    const optimize = b.option(std.builtin.Optimize, "optimize", "Prioritize performance, safety, or binary size (default: safe)") orelse .safe;

    // the library of this chapter: system-call helpers and the /proc/PID/maps and pagemap readers
    const lib = b.createModule(.{
        .root_source_file = b.path("src/lib.zig"),
        .target = target,
        .optimize = optimize,
    });

    const programs = [_][]const u8{ "vmmap", "layout", "demand", "cow", "shared" };
    for (programs) |name| {
        const exe = b.addExecutable(.{
            .name = name,
            .root_module = b.createModule(.{
                .root_source_file = b.path(b.fmt("src/{s}.zig", .{name})),
                .target = target,
                .optimize = optimize,
                .imports = &.{.{ .name = "lib", .module = lib }},
            }),
        });
        b.installArtifact(exe);
    }

    const tests = b.addTest(.{ .root_module = lib });
    const run_tests = b.addRunArtifact(tests);
    b.step("test", "Run the unit tests").dependOn(&run_tests.step);
}
