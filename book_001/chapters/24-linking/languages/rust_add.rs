// A function in Rust. `no_mangle` keeps the plain name; `extern "C"` selects the C (System V) calling convention.
// (`unsafe(...)` around the attribute is required in the 2024 edition and accepted in the older ones.)
#![no_std]
#[unsafe(no_mangle)]
pub extern "C" fn rust_add(a: i32, b: i32) -> i32 { a.wrapping_add(b) }
#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! { loop {} }
