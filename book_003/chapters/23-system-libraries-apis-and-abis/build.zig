const std = @import("std");

const Rev = struct { rev: u32, dir: []const u8, major: u32, minor: u32, map: []const u8 };
const revs = [_]Rev{
    .{ .rev = 10, .dir = "v1_0", .major = 1, .minor = 0, .map = "maps/tab-1.0.map" },
    .{ .rev = 11, .dir = "v1_1", .major = 1, .minor = 1, .map = "maps/tab-1.1.map" },
    .{ .rev = 12, .dir = "v1_2", .major = 1, .minor = 2, .map = "maps/tab-1.1.map" }, // the mistake: same soname, same version nodes
    .{ .rev = 20, .dir = "v2_0", .major = 2, .minor = 0, .map = "maps/tab-2.0.map" },
};

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});

    var lib11: *std.Build.Step.Compile = undefined;
    // one source, four revisions of the library: lib/NAME.so.MAJOR.MINOR.0 with the soname libtab.so.MAJOR
    for (revs) |r| {
        const opts = b.addOptions();
        opts.addOption(u32, "rev", r.rev);
        opts.addOption(bool, "leak", false);
        const mod = b.createModule(.{ .root_source_file = b.path("src/tab.zig"), .target = target, .optimize = .ReleaseSmall, .link_libc = true });
        mod.addOptions("options", opts);
        const lib = b.addLibrary(.{ .name = "tab", .linkage = .dynamic, .version = .{ .major = r.major, .minor = r.minor, .patch = 0 }, .root_module = mod });
        lib.version_script = b.path(r.map);
        const dest: std.Build.InstallDir = .{ .custom = r.dir };
        b.getInstallStep().dependOn(&b.addInstallArtifact(lib, .{ .dest_dir = .{ .override = dest } }).step);
        if (r.rev == 11) lib11 = lib;
    }

    // the same library as an archive (revision 1.1) for static linking (section 23.6)
    {
        const opts = b.addOptions();
        opts.addOption(u32, "rev", 11);
        opts.addOption(bool, "leak", false);
        const mod = b.createModule(.{ .root_source_file = b.path("src/tab.zig"), .target = target, .optimize = .ReleaseSmall, .link_libc = true });
        mod.addOptions("options", opts);
        const lib = b.addLibrary(.{ .name = "tab", .linkage = .static, .root_module = mod });
        const dest: std.Build.InstallDir = .{ .custom = "static" };
        b.getInstallStep().dependOn(&b.addInstallArtifact(lib, .{ .dest_dir = .{ .override = dest } }).step);
    }

    // section 23.5: the same library with a function exported by accident, once WITH the version script and once WITHOUT it
    for ([_]bool{ true, false }) |with_map| {
        const opts = b.addOptions();
        opts.addOption(u32, "rev", 11);
        opts.addOption(bool, "leak", true);
        const mod = b.createModule(.{ .root_source_file = b.path("src/tab.zig"), .target = target, .optimize = .ReleaseSmall, .link_libc = true });
        mod.addOptions("options", opts);
        const lib = b.addLibrary(.{ .name = "tab", .linkage = .dynamic, .version = .{ .major = 1, .minor = 1, .patch = 0 }, .root_module = mod });
        if (with_map) lib.version_script = b.path("maps/tab-1.1.map");
        const dest: std.Build.InstallDir = .{ .custom = if (with_map) "leak_map" else "leak_nomap" };
        b.getInstallStep().dependOn(&b.addInstallArtifact(lib, .{ .dest_dir = .{ .override = dest } }).step);
    }

    // a Zig consumer: the C header is turned into Zig declarations by translate-c (section 23.7)
    const tc = b.addTranslateC(.{ .root_source_file = b.path("include/v1_1/tab.h"), .target = target, .optimize = .Debug, .link_libc = true });
    const cm = b.createModule(.{ .root_source_file = b.path("consumer/demo.zig"), .target = target, .optimize = .Debug, .link_libc = true });
    cm.addImport("c", tc.createModule());
    const exe = b.addExecutable(.{ .name = "demo_zig", .root_module = cm });
    cm.addObjectFile(lib11.getEmittedBin()); // the file itself: no build-cache directory in the RUNPATH
    cm.addRPathSpecial("$ORIGIN/../v1_1");
    b.installArtifact(exe);

    // the library's own unit tests (revision 1.1)
    const topts = b.addOptions();
    topts.addOption(u32, "rev", 11);
    topts.addOption(bool, "leak", false);
    const tmod = b.createModule(.{ .root_source_file = b.path("src/tab.zig"), .target = target, .optimize = .Debug, .link_libc = true });
    tmod.addOptions("options", topts);
    const tests = b.addTest(.{ .root_module = tmod });
    b.step("test", "Run the library's unit tests").dependOn(&b.addRunArtifact(tests).step);
}
