// Chapter 31: the same program in Rust: no standard library, no main; core::arch::asm! is the inline assembly.
#![no_std]
#![no_main]
use core::arch::asm;

unsafe fn sys3(n: usize, a: usize, b: usize, c: usize) -> usize {
    let r: usize;
    unsafe { asm!("syscall", inlateout("rax") n => r, in("rdi") a, in("rsi") b, in("rdx") c, out("rcx") _, out("r11") _, options(nostack)) };
    r
}
#[unsafe(no_mangle)]
pub extern "C" fn _start() -> ! {
    let msg = b"hello from Rust inline asm\n";
    unsafe {
        sys3(1, 1, msg.as_ptr() as usize, msg.len());
        sys3(60, 7, 0, 0);
    }
    loop {}
}
#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! { loop {} }
