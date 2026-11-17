// Chapter 20 in Rust: slice::sort (stable), sort_unstable, binary_search / partition_point, and u64 words as a bitset.
use std::cmp::Ordering;

const N: usize = 2000;

fn data(kind: &str) -> Vec<u32> {
    let mut r: u32 = 12345;
    (0..N)
        .map(|i| {
            r = r.wrapping_mul(1664525).wrapping_add(1013904223);
            match kind {
                "random" => r >> 8,
                "sorted" => i as u32,
                "reversed" => (N - i) as u32,
                _ => 7,
            }
        })
        .collect()
}

fn count(kind: &str, stable: bool) -> usize {
    let mut v = data(kind);
    let mut n = 0usize;
    let mut cmp = |a: &u32, b: &u32| {
        n += 1;
        a.cmp(b)
    };
    if stable {
        v.sort_by(&mut cmp);
    } else {
        v.sort_unstable_by(&mut cmp);
    }
    n
}

fn main() {
    let items: Vec<(u32, u32)> = (0..30).map(|i| (i % 3, i)).collect();
    for (name, stable) in [("sort", true), ("sort_unstable", false)] {
        let mut v = items.clone();
        if stable { v.sort_by_key(|t| t.0) } else { v.sort_unstable_by_key(|t| t.0) }
        let ties_in_order = v.windows(2).all(|w| w[0].0 != w[1].0 || w[0].1 < w[1].1);
        println!("Rust    {:<22}random {}  sorted {}  reversed {}  equal {}  stable: {}",
                 name, count("random", stable), count("sorted", stable), count("reversed", stable), count("equal", stable),
                 if ties_in_order { "yes" } else { "no" });
    }
    let mut s = data("random");
    s.sort();
    let key = 5_000_000u32;
    let lower = s.partition_point(|&x| x < key);
    println!("Rust    partition_point(< {}) = {}; binary_search found it: {}", key, lower,
             s.binary_search_by(|x| match x.cmp(&key) { Ordering::Equal => Ordering::Equal, o => o }).is_ok());
    let mut words = [0u64; 2];
    for b in [2usize, 5, 64, 69] { words[b / 64] |= 1 << (b % 64); }
    let count_bits: u32 = words.iter().map(|w| w.count_ones()).sum();
    let first = (0..2).find_map(|w| {
        let x = words[w] & if w == 0 { !0u64 << 6 } else { !0u64 };
        (x != 0).then(|| w * 64 + x.trailing_zeros() as usize)
    });
    println!("Rust    marks {{2,5,64,69}}: count {}, first set bit at or after 6: {}", count_bits, first.unwrap());
}
