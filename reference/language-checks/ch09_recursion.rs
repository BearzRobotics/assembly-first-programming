// Infinite recursion in Rust (the compiler warns that it never returns; that is the point).
#[allow(unconditional_recursion)]
fn depth(n: u64) -> u64 { let pad = [n as u8; 64]; depth(n + 1) + pad[0] as u64 }
fn main() { println!("{}", depth(std::env::args().count() as u64)); }
