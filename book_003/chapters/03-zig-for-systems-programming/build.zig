const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // options given on the command line: zig build -Dgreeting=hi -Dverbose
    const greeting = b.option([]const u8, "greeting", "text compiled into target.zig") orelse "hello";
    const verbose = b.option(bool, "verbose", "set a compile-time flag") orelse false;
    const options = b.addOptions();
    options.addOption([]const u8, "greeting", greeting);
    options.addOption(bool, "verbose", verbose);

    const test_step = b.step("test", "Run the unit tests of every program");
    const run_step = b.step("run", "Run target (pass arguments after --)");

    const programs = [_][]const u8{ "layout", "alloc", "errs", "comptime_demo", "overflow", "stdtour", "target", "useheader" };
    for (programs) |name| {
        const mod = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/{s}.zig", .{name})),
            .target = target,
            .optimize = optimize,
        });
        if (std.mem.eql(u8, name, "target")) mod.addOptions("config", options);
        if (std.mem.eql(u8, name, "useheader")) {
            // C headers are translated by the build system: the result is an ordinary Zig module
            const tc = b.addTranslateC(.{ .root_source_file = b.path("c/shim.h"), .target = target, .optimize = optimize, .link_libc = true });
            mod.addImport("c", tc.createModule());
            mod.link_libc = true;
        }
        const exe = b.addExecutable(.{ .name = name, .root_module = mod });
        b.installArtifact(exe);
        test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = mod })).step);
        if (std.mem.eql(u8, name, "target")) {
            const run = b.addRunArtifact(exe);
            run.addPassthruArgs(); // the arguments after "--" on the command line
            run_step.dependOn(&run.step);
        }
    }

    // A static library written in Zig, and a C program (compiled by Zig's bundled clang) that links it.
    const lib_mod = b.createModule(.{ .root_source_file = b.path("src/cabi.zig"), .target = target, .optimize = optimize });
    const lib = b.addLibrary(.{ .name = "zigabi", .linkage = .static, .root_module = lib_mod });
    b.installArtifact(lib);
    const c_mod = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true });
    c_mod.addCSourceFile(.{ .file = b.path("c/user.c"), .flags = &.{"-std=c11"} });
    c_mod.linkLibrary(lib);
    b.installArtifact(b.addExecutable(.{ .name = "cuser", .root_module = c_mod }));
}
