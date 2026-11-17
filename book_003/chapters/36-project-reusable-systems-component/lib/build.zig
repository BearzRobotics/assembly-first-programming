const std = @import("std");

/// The faults of the control libraries (built with -Dfault=NAME); the default is no fault.
pub const Fault = enum { none, no_generation, unstable_ties, leak_on_cancel, abi_break, require_out };

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.option(std.builtin.OptimizeMode, "optimize", "optimization mode (default: safe)") orelse .safe;
    const fault = b.option(Fault, "fault", "build a control library with one deliberate fault") orelse .none;
    const options = b.addOptions();
    options.addOption(Fault, "fault", fault);

    // The Zig module: what other Zig projects import (`b.dependency("ztimer", .{}).module("ztimer")`).
    const zig_module = b.addModule("ztimer", .{ .root_source_file = b.path("src/root.zig"), .target = target, .optimize = optimize });
    zig_module.addOptions("config", options);

    // The C library, static and shared.  Position-independent so that either can be linked into any program; no libc.
    const capi = b.createModule(.{ .root_source_file = b.path("src/capi.zig"), .target = target, .optimize = optimize, .pic = true, .sanitize_c = .off });
    capi.addOptions("config", options);
    const static = b.addLibrary(.{ .name = "ztimer", .linkage = .static, .root_module = capi });
    static.bundle_compiler_rt = true; // a static library is linked by someone else's linker: it must carry the compiler runtime it needs
    b.installArtifact(static);
    const shared_mod = b.createModule(.{ .root_source_file = b.path("src/capi.zig"), .target = target, .optimize = optimize, .pic = true, .sanitize_c = .off });
    shared_mod.addOptions("config", options);
    const shared = b.addLibrary(.{ .name = "ztimer", .linkage = .dynamic, .version = .{ .major = 1, .minor = 0, .patch = 0 }, .root_module = shared_mod });
    shared.version_script = b.path("ztimer.map");
    b.installArtifact(shared);
    b.installFile("include/ztimer.h", "include/ztimer.h");

    // Unit tests of the Zig core.
    const test_mod = b.createModule(.{ .root_source_file = b.path("src/ztimer.zig"), .target = target, .optimize = .Debug });
    test_mod.addOptions("config", options);
    const run_tests = b.addRunArtifact(b.addTest(.{ .root_module = test_mod }));
    b.step("test", "Run the unit tests").dependOn(&run_tests.step);
}
