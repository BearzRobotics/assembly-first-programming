// 3.6: the C library version is part of the target. `-target x86_64-linux-gnu.2.17` builds against glibc 2.17's symbols,
// so the program runs on systems as old as that. This program uses only old functions.
extern "c" fn write(fd: c_int, buf: [*]const u8, count: usize) isize;

pub fn main() void {
    const msg = "glibcver\n";
    _ = write(1, msg, msg.len);
}
