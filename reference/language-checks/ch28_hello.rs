// ch28_hello.rs - Chapter 28 in Rust: the hello of hello.asm. no_std and no_main: no runtime, the firmware calls efi_main.
// extern "efiapi" is the calling convention UEFI specifies (the Microsoft x64 convention on x86-64). The standard library has no
// x86_64-unknown-uefi build on this machine, so the program is compiled for the installed Windows (COFF) target as an object
// file and linked with ld, exactly like the assembly programs.
#![no_std]
#![no_main]

use core::ffi::c_void;

#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! {
    loop {}
}

#[repr(C)]
pub struct TextOutput {
    reset: usize,
    output_string: extern "efiapi" fn(*mut TextOutput, *const u16) -> usize,
}

#[repr(C)]
pub struct SystemTable {
    header: [u8; 24],
    firmware_vendor: *const u16,
    firmware_revision: u32,
    console_in_handle: usize,
    con_in: usize,
    console_out_handle: usize,
    con_out: *mut TextOutput,
}

// UCS-2 text made at compile time from ASCII (const fn: no allocation, no runtime)
const fn ucs2<const N: usize>(s: &str) -> [u16; N] {
    let b = s.as_bytes();
    let mut out = [0u16; N];
    let mut i = 0;
    while i < b.len() {
        out[i] = b[i] as u16;
        i += 1;
    }
    out
}
static MSG: [u16; 19] = ucs2("Hello from Rust!\r\n");

#[unsafe(no_mangle)]
pub extern "efiapi" fn efi_main(_image: *mut c_void, st: *mut SystemTable) -> usize {
    unsafe {
        let out = (*st).con_out;
        ((*out).output_string)(out, MSG.as_ptr());
    }
    0
}
