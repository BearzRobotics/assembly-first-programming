// Rust calling an assembly function: an `unsafe extern "C"` block declares it (calling it is `unsafe` too:
// the compiler cannot check the assembly).
#![no_std]
unsafe extern "C" {
    fn asm_double(x: i32) -> i32;
}
#[unsafe(no_mangle)]
pub extern "C" fn rust_quad(x: i32) -> i32 {
    unsafe { asm_double(asm_double(x)) }
}
#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! { loop {} }
