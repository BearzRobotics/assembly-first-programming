//! deps FILE: list the shared libraries an ELF program asks for (DT_NEEDED) and where the dynamic loader would find each one,
//! following the search order of ld.so(8): DT_RPATH (only if there is no DT_RUNPATH), LD_LIBRARY_PATH, DT_RUNPATH, the default
//! directories.  It does not read /etc/ld.so.cache, so a library found only through the cache is reported as not found.
const std = @import("std");
const linux = std.os.linux;

const Phdr = extern struct { type: u32, flags: u32, offset: u64, vaddr: u64, paddr: u64, filesz: u64, memsz: u64, @"align": u64 };
const Dyn = extern struct { tag: i64, val: u64 };
const DT_NEEDED = 1;
const DT_STRTAB = 5;
const DT_RPATH = 15;
const DT_RUNPATH = 29;

fn read_file(gpa: std.mem.Allocator, path: [:0]const u8) ![]u8 {
    const rc = linux.open(path.ptr, .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(rc) != .SUCCESS) return error.OpenFailed;
    const fd: i32 = @intCast(rc);
    defer _ = linux.close(fd);
    const size = linux.lseek(fd, 0, linux.SEEK.END);
    const buf = try gpa.alloc(u8, size);
    var done: usize = 0;
    while (done < size) {
        const n = linux.pread(fd, buf.ptr + done, size - done, @intCast(done));
        if (linux.errno(n) != .SUCCESS or n == 0) return error.ReadFailed;
        done += n;
    }
    return buf;
}

fn exists(gpa: std.mem.Allocator, path: []const u8) bool {
    const z = gpa.dupeSentinel(u8, path, 0) catch return false;
    defer gpa.free(z);
    const rc = linux.open(z.ptr, .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(rc) != .SUCCESS) return false;
    _ = linux.close(@intCast(rc));
    return true;
}

fn cstr(buf: []const u8, off: usize) []const u8 {
    return std.mem.sliceTo(buf[off..], 0);
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.arena.allocator();
    var obuf: [4096]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &obuf);
    const w = &fw.interface;
    defer w.flush() catch {};
    const args = try init.minimal.args.toSlice(gpa);
    if (args.len != 2) return w.writeAll("usage: deps FILE\n");
    const data = try read_file(gpa, args[1]);
    const phoff = std.mem.readInt(u64, data[32..40], .little);
    const phnum = std.mem.readInt(u16, data[56..58], .little);
    var phdrs: [64]Phdr = undefined;
    for (0..phnum) |i| phdrs[i] = std.mem.bytesToValue(Phdr, data[phoff + i * 56 ..][0..56]);
    var dyn_off: ?u64 = null;
    var dyn_size: u64 = 0;
    for (phdrs[0..phnum]) |p| if (p.type == 2) {
        dyn_off = p.offset;
        dyn_size = p.filesz;
    };
    const doff = dyn_off orelse return w.writeAll("no dynamic section: statically linked\n");
    // DT_STRTAB is an address; find the file offset through the PT_LOAD that contains it
    var strtab_addr: u64 = 0;
    var i: usize = 0;
    while (i < dyn_size / 16) : (i += 1) {
        const d = std.mem.bytesToValue(Dyn, data[doff + i * 16 ..][0..16]);
        if (d.tag == DT_STRTAB) strtab_addr = d.val;
    }
    var strtab_off: u64 = 0;
    for (phdrs[0..phnum]) |p| if (p.type == 1 and strtab_addr >= p.vaddr and strtab_addr < p.vaddr + p.filesz) {
        strtab_off = strtab_addr - p.vaddr + p.offset;
    };
    var needed: [64][]const u8 = undefined;
    var nneeded: usize = 0;
    var rpath: ?[]const u8 = null;
    var runpath: ?[]const u8 = null;
    i = 0;
    while (i < dyn_size / 16) : (i += 1) {
        const d = std.mem.bytesToValue(Dyn, data[doff + i * 16 ..][0..16]);
        switch (d.tag) {
            DT_NEEDED => {
                needed[nneeded] = cstr(data, strtab_off + d.val);
                nneeded += 1;
            },
            DT_RPATH => rpath = cstr(data, strtab_off + d.val),
            DT_RUNPATH => runpath = cstr(data, strtab_off + d.val),
            else => {},
        }
    }
    const origin = std.fs.path.dirname(args[1]) orelse ".";
    try w.print("RPATH   {s}\nRUNPATH {s}\n", .{ rpath orelse "-", runpath orelse "-" });
    // the search list, in the order of ld.so(8)
    var dirs: std.ArrayList([]const u8) = .empty;
    const expand = struct {
        fn go(a: std.mem.Allocator, list: *std.ArrayList([]const u8), s: []const u8, org: []const u8) !void {
            var it = std.mem.splitScalar(u8, s, ':');
            while (it.next()) |d| {
                if (d.len == 0) continue;
                const e = try std.mem.replaceOwned(u8, a, d, "$ORIGIN", org);
                try list.append(a, try std.mem.replaceOwned(u8, a, e, "${ORIGIN}", org));
            }
        }
    }.go;
    if (runpath == null) if (rpath) |r| try expand(gpa, &dirs, r, origin);
    if (init.environ_map.get("LD_LIBRARY_PATH")) |l| try expand(gpa, &dirs, l, origin);
    if (runpath) |r| try expand(gpa, &dirs, r, origin);
    for ([_][]const u8{ "/lib/x86_64-linux-gnu", "/usr/lib/x86_64-linux-gnu", "/lib", "/usr/lib" }) |d| try dirs.append(gpa, d);
    for (needed[0..nneeded]) |n| {
        var found: ?[]const u8 = null;
        for (dirs.items) |d| {
            const p = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ d, n });
            if (exists(gpa, p)) {
                found = p;
                break;
            }
        }
        try w.print("{s} => {s}\n", .{ n, found orelse "not found" });
    }
}
