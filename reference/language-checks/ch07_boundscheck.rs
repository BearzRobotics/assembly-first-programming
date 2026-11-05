#[unsafe(no_mangle)]
pub fn get(a: &[i32], i: usize) -> i32 { a[i] }
