use std::io::stdin;
fn main() { let mut s = String::new(); let n = stdin().read_line(&mut s).unwrap(); println!("read {} bytes, String capacity now {}", n, s.capacity()); }
