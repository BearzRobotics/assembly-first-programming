const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // two versions of the same library: soname libgreet.so.1 (interface 1) and libgreet.so.2 (interface 2), each in its own directory
    var libs: [2]*std.Build.Step.Compile = undefined;
    for ([_]u32{ 1, 2 }, 0..) |abi, i| {
        const opts = b.addOptions();
        opts.addOption(u32, "abi", abi);
        const mod = b.createModule(.{ .root_source_file = b.path("src/libgreet.zig"), .target = target, .optimize = .ReleaseSmall }); // Debug would add dozens of __ubsan_handle_* exports
        mod.addOptions("options", opts);
        const lib = b.addLibrary(.{ .name = "greet", .linkage = .dynamic, .version = .{ .major = abi, .minor = 0, .patch = 0 }, .root_module = mod });
        const dest: std.Build.InstallDir = .{ .custom = b.fmt("v{d}", .{abi}) };
        b.getInstallStep().dependOn(&b.addInstallArtifact(lib, .{ .dest_dir = .{ .override = dest } }).step);
        libs[i] = lib;
    }

    // programs linked against interface 1 of libgreet.  They find it through a RUNPATH of $ORIGIN/../v1 (section 9.7).
    inline for (.{ "host", "gotwalk" }) |name| {
        const m = b.createModule(.{ .root_source_file = b.path("src/" ++ name ++ ".zig"), .target = target, .optimize = optimize, .link_libc = true });
        m.addObjectFile(libs[0].getEmittedBin()); // the file itself, so that no build-cache directory ends up in the RUNPATH
        m.addRPathSpecial("$ORIGIN/../v1");
        const exe = b.addExecutable(.{ .name = name, .root_module = m });
        exe.link_z_lazy = true; // lazy binding: the GOT starts out pointing at the PLT (section 9.5)
        b.installArtifact(exe);
    }

    // a program that loads libraries by itself
    const lh = b.createModule(.{ .root_source_file = b.path("src/loadhost.zig"), .target = target, .optimize = optimize, .link_libc = true });
    b.installArtifact(b.addExecutable(.{ .name = "loadhost", .root_module = lh }));

    // the LD_PRELOAD shim
    const sm = b.createModule(.{ .root_source_file = b.path("src/shim.zig"), .target = target, .optimize = .ReleaseSmall, .link_libc = true });
    b.installArtifact(b.addLibrary(.{ .name = "shim", .linkage = .dynamic, .root_module = sm }));
}
