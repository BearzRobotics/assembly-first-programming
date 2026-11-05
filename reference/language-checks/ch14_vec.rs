// Chapter 14: how a Rust Vec grows.
fn main() {
    let mut v: Vec<u32> = Vec::new();
    let mut last = v.capacity();
    print!("Vec<u32> capacity as we push 1..=70: {}", last);
    for i in 1..=70u32 {
        v.push(i);
        if v.capacity() != last {
            last = v.capacity();
            print!(" -> {} (at len {})", last, v.len());
        }
    }
    println!();
}
