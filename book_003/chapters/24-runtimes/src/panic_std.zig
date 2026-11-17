//! panic_std: the same broken promise as `rt_panic explicit`, on Zig's own start-up code and default panic handler (section 24.5).
pub fn main() void {
    @panic("the program gave up");
}
