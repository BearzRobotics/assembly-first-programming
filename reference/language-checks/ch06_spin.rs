#![no_std]
#[unsafe(no_mangle)]
pub extern "C" fn spin() -> ! { loop {} }
#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! { loop {} }
