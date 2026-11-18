use std::mem::size_of;
#[repr(C)] struct A { a: u8, b: u16, c: u8, d: u32, e: u8 }
struct B { a: u8, b: u16, c: u8, d: u32, e: u8 }
fn main() { println!("Rust repr(C) size {}", size_of::<A>()); println!("Rust plain size {}", size_of::<B>()); }
