fn c(n: usize) -> usize { let a = [1usize, 2, 3]; a[n] }
fn b(n: usize) -> usize { c(n) + 1 }
fn a(n: usize) -> usize { b(n) + 1 }
fn main() { println!("{}", a(std::env::args().count() + 5)); }
