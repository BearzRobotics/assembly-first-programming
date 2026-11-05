#![no_std]
pub extern "C" fn plain_add(a: i32, b: i32) -> i32 { a.wrapping_add(b) }
#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! { loop {} }
