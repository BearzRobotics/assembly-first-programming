// Chapter 13: Rust's sort and binary_search, with the comparisons counted.
fn main() {
    let mut small: Vec<u32> = Vec::new();
    let mut x: u32 = 12345;
    for _ in 0..1000 {
        x = x.wrapping_mul(1664525).wrapping_add(1013904223);
        small.push(x >> 16);
    }
    let mut calls = 0u64;
    small.sort_by(|a, b| { calls += 1; a.cmp(b) });
    println!("Rust sort 1000 pseudo-random numbers: {} comparisons (sorted: {})", calls, small.is_sorted());
    let big: Vec<u32> = (0..1_000_000u32).map(|i| 2 * i).collect();
    for t in [1_999_998u32, 7] {
        let mut calls = 0u64;
        let r = big.binary_search_by(|v| { calls += 1; v.cmp(&t) });
        println!("Rust binary_search for {} in 1000000: {:?}, {} comparisons", t, r, calls);
    }
}
