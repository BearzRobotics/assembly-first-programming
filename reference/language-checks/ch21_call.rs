// ch21_call.rs: Rust calling the assembly functions of mathlib.asm (and libc's puts) through the C ABI.
use std::ffi::{c_char, c_int, c_long, c_void};

#[repr(C)]
struct MinMax {
    min: c_long,
    max: c_long,
}

unsafe extern "C" {
    fn puts(s: *const c_char) -> c_int;
    fn fflush(stream: *mut c_void) -> c_int; // libc buffers its own output; Rust's println! has its own buffer
    fn sum_ints(values: *const c_int, count: usize) -> c_long;
    fn clamp(x: c_int, low: c_int, high: c_int) -> c_int;
    fn min_max(values: *const c_long, count: usize) -> MinMax;
}

fn main() {
    let scores: [c_int; 7] = [14, 9, 17, 3, 12, 18, 8];
    let big: [c_long; 4] = [40, -7, 1_000_000_000_000, 5];
    unsafe {
        puts(c"hello from Rust through libc".as_ptr());
        fflush(std::ptr::null_mut()); // flush libc's buffer so the lines appear in order
        println!("sum_ints = {}", sum_ints(scores.as_ptr(), scores.len()));
        println!("clamp(25,3,18) = {}", clamp(25, 3, 18));
        let mm = min_max(big.as_ptr(), big.len());
        println!("min_max = {} .. {}", mm.min, mm.max);
    }
}
