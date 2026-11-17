// The same, plus a function that glibc added in version 2.25: getrandom. Against glibc 2.17 the linker cannot find it.
extern "c" fn write(fd: c_int, buf: [*]const u8, count: usize) isize;
extern "c" fn getrandom(buf: [*]u8, len: usize, flags: c_uint) isize;

pub fn main() void {
    const msg = "glibcver_new\n";
    _ = write(1, msg, msg.len);
    var b: [4]u8 = undefined;
    _ = getrandom(&b, b.len, 0);
}
